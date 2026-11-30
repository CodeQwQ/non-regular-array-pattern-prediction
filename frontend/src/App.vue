<!-- 文件基本信息：frontend/src/App.vue
用途：真实 API 驱动的项目绑定、训练、评价、结果查看和下载页面。
输入：用户选择的 HFSS `.aedt` 文件、兼容的服务器绝对路径、阵列手工位置、JSON 文件或 JSON 文本和模式选择；后端任务/结果响应。
输出：项目状态、任务状态、总阵结果数据预览和下载动作。
维护：修改页面状态时同步 UI 验收场景、API client、目录索引和 E2E 测试。
-->
<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { api, saveTaskDownload } from './api/client'

const projects = ref([])
const activeProjectId = ref('')
const hfssPath = ref('')
const projectFile = ref(null)
const projectName = ref('')
const projectSearch = ref('')
const inputText = ref('')
const manualUnitCount = ref(1)
const manualUnits = ref([createManualUnit(1)])
const modes = ref(['prediction'])
const task = ref(null)
const result = ref(null)
const busy = ref(false)
const errorMessage = ref('')
const notice = ref('')
let pollTimer = null

const activeProject = computed(() => projects.value.find((item) => item.project_id === activeProjectId.value) || null)
const canPredict = computed(() => activeProject.value?.model_status === 'ready')
const canValidate = computed(() => Boolean(activeProject.value))
const terminal = computed(() => task.value && !['queued', 'running'].includes(task.value.status))
const filteredProjects = computed(() => {
  const query = projectSearch.value.trim().toLowerCase()
  return projects.value.filter((project) => !query || project.project_name.toLowerCase().includes(query))
})

function projectStatus(project) {
  if (project.model_status === 'ready') return '已训练'
  if (['ready', 'ready_to_train'].includes(project.binding_status)) return '已绑定'
  return '待配置'
}

function createManualUnit(unitId) {
  return {
    unit_id: unitId,
    i: Math.floor((unitId - 1) / 5) + 1,
    j: ((unitId - 1) % 5) + 1,
    x: unitId === 1 ? 0 : '',
    y: unitId === 1 ? 0 : '',
  }
}

function resizeManualUnits() {
  const count = Math.max(1, Math.min(100, Number(manualUnitCount.value) || 1))
  manualUnitCount.value = count
  const previous = manualUnits.value
  manualUnits.value = Array.from({ length: count }, (_, index) => ({
    ...createManualUnit(index + 1),
    ...(previous[index] || {}),
    unit_id: index + 1,
    i: Math.floor(index / 5) + 1,
    j: (index % 5) + 1,
  }))
}

function manualInput() {
  const units = manualUnits.value.map((unit) => {
    const x = Number(unit.x)
    const y = Number(unit.y)
    if (!Number.isFinite(x) || !Number.isFinite(y)) throw new Error('请完整填写手工位置表中的 x、y 坐标')
    return { ...unit, x, y }
  })
  return { unit_count: units.length, units }
}

async function importJsonFile(event) {
  const file = event.target.files?.[0]
  if (!file) return
  try {
    const text = await file.text()
    JSON.parse(text)
    inputText.value = text
    notice.value = `已导入 ${file.name}。JSON 输入优先于手工位置表。`
    errorMessage.value = ''
  } catch {
    showError(new Error('JSON 文件无法解析'))
  } finally {
    event.target.value = ''
  }
}

function chartPoints(records, field) {
  const cut = (records || []).filter((record) => Number(record['Theta[deg]']) === 0).sort((a, b) => Number(a['Phi[deg]']) - Number(b['Phi[deg]']))
  if (!cut.length) return ''
  const values = cut.map((record) => Number(record[field]))
  const min = Math.min(...values)
  const max = Math.max(...values)
  const span = max - min || 1
  return cut.map((record, index) => {
    const x = (index / Math.max(cut.length - 1, 1)) * 560 + 20
    const y = 180 - ((Number(record[field]) - min) / span) * 150
    return `${x.toFixed(2)},${y.toFixed(2)}`
  }).join(' ')
}

function comparisonChartPoints(records, field) {
  return {
    prediction: chartPoints(records?.prediction?.records, field),
    validation: chartPoints(records?.validation?.records, field),
  }
}

function showError(error) {
  errorMessage.value = error?.message || String(error)
}

async function loadProjects() {
  try {
    const data = await api.listProjects()
    projects.value = data.items || []
    if (!activeProjectId.value && projects.value.length) activeProjectId.value = projects.value[0].project_id
  } catch (error) {
    showError(error)
  }
}

function selectProjectFile(event) {
  const file = event.target.files?.[0]
  event.target.value = ''
  if (!file) return
  if (!file.name.toLowerCase().endsWith('.aedt')) return showError(new Error('请选择 .aedt HFSS 工程文件'))
  projectFile.value = file
  hfssPath.value = file.name
  notice.value = `已选择 ${file.name}，点击“绑定工程”提交。`
  errorMessage.value = ''
}

function resetProjectDraft() {
  hfssPath.value = ''
  projectFile.value = null
  projectName.value = ''
  activeProjectId.value = ''
  task.value = null
  result.value = null
  notice.value = ''
  errorMessage.value = ''
}

async function bindProject() {
  if (!projectFile.value && !hfssPath.value.trim()) return showError(new Error('请选择 HFSS .aedt 工程文件'))
  busy.value = true
  errorMessage.value = ''
  try {
    const created = await api.createProject(projectFile.value || hfssPath.value.trim(), projectName.value.trim())
    activeProjectId.value = created.project_id
    notice.value = '工程绑定成功，等待开始训练。'
    await loadProjects()
  } catch (error) {
    showError(error)
  } finally {
    busy.value = false
  }
}

async function startTraining() {
  if (!activeProject.value) return showError(new Error('请先绑定工程'))
  busy.value = true
  errorMessage.value = ''
  try {
    const created = await api.startTraining(activeProject.value.project_id)
    await pollTask(created.task_id)
    await loadProjects()
  } catch (error) {
    showError(error)
  } finally {
    busy.value = false
  }
}

function toggleMode(mode) {
  if (modes.value.includes(mode)) {
    if (modes.value.length > 1) modes.value = modes.value.filter((item) => item !== mode)
  } else {
    modes.value = [...modes.value, mode]
  }
}

async function evaluate() {
  if (!activeProject.value) return showError(new Error('请先绑定工程'))
  if (!modes.value.length) return showError(new Error('至少选择预测或验证一种模式'))
  let input
  try {
    input = inputText.value.trim() ? JSON.parse(inputText.value) : manualInput()
  } catch (error) {
    return showError(error instanceof SyntaxError ? new Error('阵列输入必须是合法 JSON') : error)
  }
  busy.value = true
  errorMessage.value = ''
  result.value = null
  try {
    const created = await api.createEvaluation(activeProject.value.project_id, input, modes.value)
    await pollTask(created.task_id)
    if (task.value?.result_available) result.value = await api.getResults(created.task_id)
  } catch (error) {
    showError(error)
  } finally {
    busy.value = false
  }
}

function pollTask(taskId) {
  return new Promise((resolve, reject) => {
    if (pollTimer) clearInterval(pollTimer)
    const tick = async () => {
      try {
        task.value = await api.getTask(taskId)
        if (!['queued', 'running'].includes(task.value.status)) {
          clearInterval(pollTimer)
          pollTimer = null
          resolve(task.value)
        }
      } catch (error) {
        clearInterval(pollTimer)
        pollTimer = null
        reject(error)
      }
    }
    tick()
    pollTimer = setInterval(tick, 1000)
  })
}

onMounted(loadProjects)
onUnmounted(() => pollTimer && clearInterval(pollTimer))
</script>

<template>
  <div class="app-shell">
    <aside class="sidebar">
      <div class="brand"><span class="brand-mark">A</span><div><strong>ArrayLab</strong><small>阵列预测工作台</small></div></div>
      <div class="sidebar-section-title">项目</div>
      <div class="project-search"><span>⌕</span><input v-model="projectSearch" aria-label="搜索项目" placeholder="搜索项目" /></div>
      <div class="project-list">
        <button v-for="project in filteredProjects" :key="project.project_id" class="project-item" :class="{ active: project.project_id === activeProjectId }" type="button" @click="activeProjectId = project.project_id">
          <span class="project-icon">▦</span><span class="project-copy"><b>{{ project.project_name }}</b><small>{{ projectStatus(project) }}</small></span>
        </button>
        <p v-if="!filteredProjects.length" class="sidebar-empty">暂无项目</p>
      </div>
      <button class="new-project" type="button" @click="resetProjectDraft">＋ 新建项目</button>
      <div class="sidebar-foot"><span class="online-dot"></span> 后端服务已连接</div>
    </aside>

    <main class="workspace">
      <header class="topbar"><div><p class="crumb">工作台 / 项目详情</p><h1>{{ activeProject?.project_name || '非规则阵列方向图预测' }}</h1><p class="subtitle">配置阵列参数，训练预测模型并查看方向图结果。</p></div><span class="status-pill" :class="{ running: busy }"><i></i>{{ busy ? '任务处理中' : activeProject?.model_status === 'ready' ? '训练完成' : activeProject ? '工程已就绪' : '待配置' }}</span></header>

      <section class="panel source-panel">
        <div class="panel-heading"><div><h2>01 <span>HFSS 工程绑定</span></h2><p>选择包含单元和底板配置的 HFSS 工程文件。</p></div><span class="panel-tag">SOURCE</span></div>
        <div class="file-card"><div class="file-icon">▱</div><div class="file-details"><b>{{ activeProject?.hfss_project_name || projectFile?.name || '尚未绑定 HFSS 工程' }}</b><span>{{ activeProject?.hfss_project_path || projectFile?.name || '选择工程后显示文件名' }}</span></div><span class="file-state" :class="{ ready: activeProject }">{{ activeProject ? '已绑定' : '等待选择' }}</span></div>
        <div class="source-actions"><label class="outline-button file-button" :class="{ disabled: busy }">浏览并选择工程<input aria-label="选择 HFSS 工程文件" class="visually-hidden" type="file" accept=".aedt,application/octet-stream" :disabled="busy" @change="selectProjectFile" /></label><button class="primary-button" type="button" :disabled="busy || (!projectFile && !hfssPath.trim())" @click="bindProject">绑定工程</button></div>
        <p class="field-help">使用服务器桌面上的资源管理器选择 `.aedt` 文件，系统会校验工程并建立绑定。</p>
      </section>

      <section class="panel training-panel"><div class="panel-heading"><div><h2>02 <span>模型训练</span></h2><p>工程绑定成功后生成训练数据并训练预测模型。</p></div><span class="panel-tag">TRAINING</span></div><div class="training-row"><div class="progress-track"><span :style="{ width: activeProject?.model_status === 'ready' ? '100%' : busy ? '48%' : '0%' }"></span></div><span class="training-status">{{ task?.current_stage || (activeProject?.model_status === 'ready' ? '模型已就绪' : '等待开始') }}</span><button class="primary-button" :disabled="busy || !activeProject" @click="startTraining">{{ busy ? '训练中…' : '开始训练' }}</button></div></section>

      <section class="panel input-panel"><div class="panel-heading"><div><h2>03 <span>阵列输入与评价</span></h2><p>通过 JSON 或网页位置表输入非规则阵列，选择评价模式。</p></div><span class="panel-tag">EVALUATION</span></div><div class="input-grid"><div><label for="position-json-file">导入 JSON 文件</label><input id="position-json-file" class="file-input" type="file" accept=".json,application/json" @change="importJsonFile" /><label for="array-input">JSON 文本（与手工表同时存在时优先）</label><textarea id="array-input" v-model="inputText" rows="8" placeholder='{"unit_count":1,"units":[{"unit_id":1,"i":1,"j":1,"x":0,"y":0}]}'></textarea></div><div><div class="table-toolbar"><label for="manual-unit-count">网页位置表</label><input id="manual-unit-count" v-model.number="manualUnitCount" type="number" min="1" max="100" /><button class="outline-button compact" type="button" @click="resizeManualUnits">生成</button></div><div class="manual-table-wrap"><table class="manual-table"><thead><tr><th>unit_id</th><th>i</th><th>j</th><th>x（mil）</th><th>y（mil）</th></tr></thead><tbody><tr v-for="unit in manualUnits" :key="unit.unit_id"><td>{{ unit.unit_id }}</td><td>{{ unit.i }}</td><td>{{ unit.j }}</td><td><input v-model="unit.x" :aria-label="`第 ${unit.unit_id} 个单元 x 坐标`" type="number" step="any" /></td><td><input v-model="unit.y" :aria-label="`第 ${unit.unit_id} 个单元 y 坐标`" type="number" step="any" /></td></tr></tbody></table></div></div></div><div class="mode-row"><span>执行模式</span><button type="button" :class="{ selected: modes.includes('prediction') }" @click="toggleMode('prediction')">预测</button><button type="button" :class="{ selected: modes.includes('validation') }" @click="toggleMode('validation')">验证</button><button class="primary-button evaluate-button" type="button" :disabled="busy || !activeProject" @click="evaluate">执行所选任务</button></div><p v-if="!canPredict && modes.includes('prediction')" class="field-help">预测需要训练成功的模型。</p></section>

      <section class="panel task-panel"><div class="panel-heading"><div><h2>04 <span>任务状态</span></h2><p>实时查看训练、预测和验证任务进度。</p></div><span class="panel-tag">STATUS</span></div><div v-if="task" class="task-state"><span class="status-pill" :class="{ running: !terminal, failed: ['failed','partial_success'].includes(task.status) }"><i></i>{{ task.status }}</span><div><b>{{ task.current_stage || '任务已创建' }}</b><span>{{ task.message || task.task_id }}</span></div><div class="branch-state">预测 {{ task.prediction_status || '未选择' }} · 验证 {{ task.validation_status || '未选择' }}</div></div><p v-else class="empty-state">尚未创建任务。</p></section>

      <section v-if="result" class="panel result-panel"><div class="panel-heading"><div><h2>05 <span>方向图预测与验证</span></h2><p>展示合成总阵幅度和相位结果，可下载完整结果包。</p></div><button class="outline-button" type="button" @click="saveTaskDownload(task.task_id)">下载完整结果</button></div><p class="result-meta">模式：{{ result.mode }} · 结果文件：{{ result.files?.length || 0 }} 个</p><div v-if="result.mode === 'comparison'" class="comparison-card"><h3>预测与验证对比</h3><p class="result-meta">双模式结果使用同一输入。误差指标：{{ JSON.stringify(result.comparison?.metrics || {}) }}</p><div class="charts"><div class="chart-card"><h4>总阵幅度对比 · Theta=0°</h4><svg viewBox="0 0 600 200" role="img" aria-label="预测验证总阵幅度对比图"><polyline :points="comparisonChartPoints(result.total_array_result, 'ECP_dB').prediction" fill="none" stroke="#6876e9" stroke-width="2"/><polyline :points="comparisonChartPoints(result.total_array_result, 'ECP_dB').validation" fill="none" stroke="#e66f6f" stroke-width="2"/></svg></div><div class="chart-card"><h4>总阵相位对比 · Theta=0°</h4><svg viewBox="0 0 600 200" role="img" aria-label="预测验证总阵相位对比图"><polyline :points="comparisonChartPoints(result.total_array_result, 'ECP_Phase_deg').prediction" fill="none" stroke="#6876e9" stroke-width="2"/><polyline :points="comparisonChartPoints(result.total_array_result, 'ECP_Phase_deg').validation" fill="none" stroke="#e66f6f" stroke-width="2"/></svg></div></div></div><div v-for="(pattern, mode) in result.total_array_result" :key="mode" class="result-block"><h3>{{ mode }}</h3><div class="charts"><div class="chart-card"><h4>总阵幅度 · Theta=0°</h4><svg viewBox="0 0 600 200" role="img" :aria-label="`总阵幅度图 ${mode}`"><polyline :points="chartPoints(pattern?.records, 'ECP_dB')" fill="none" stroke="#6876e9" stroke-width="2"/></svg></div><div class="chart-card"><h4>总阵相位 · Theta=0°</h4><svg viewBox="0 0 600 200" role="img" :aria-label="`总阵相位图 ${mode}`"><polyline :points="chartPoints(pattern?.records, 'ECP_Phase_deg')" fill="none" stroke="#e66f6f" stroke-width="2"/></svg></div></div><pre>{{ JSON.stringify(pattern?.records?.slice(0, 3), null, 2) }}</pre></div></section>
      <p v-if="notice" class="notice">{{ notice }}</p><p v-if="errorMessage" class="error">{{ errorMessage }}</p><p v-if="terminal && task?.status === 'partial_success'" class="hint">一个分支成功、另一个分支失败；页面保留成功分支结果。</p><footer>ArrayLab · 非规则阵列方向图预测 · 结果和日志由后端持久化</footer>
    </main>
  </div>
</template>

