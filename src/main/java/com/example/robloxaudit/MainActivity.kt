package com.example.robloxaudit

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.io.File
import java.util.ArrayDeque
import java.util.Calendar
import java.util.Locale
import java.util.zip.ZipFile
import kotlin.math.sin

class MainActivity : Activity() {

    private val BG = Color.parseColor("#0B1411")
    private val SIDEBAR_BG = Color.parseColor("#09110E")
    private val CONTENT_BG = Color.parseColor("#0E1814")
    private val CARD_BG = Color.parseColor("#13211B")
    private val CARD_BG_DEEP = Color.parseColor("#0B1410")
    private val CARD_BG_ALT = Color.parseColor("#182C22")
    private val BORDER = Color.parseColor("#243A30")
    private val TEXT = Color.parseColor("#E7F2EC")
    private val MUTED = Color.parseColor("#8AA196")
    private val ACCENT = Color.parseColor("#B7E3A6")
    private val ACCENT_DARK = Color.parseColor("#0B1511")
    private val OK = Color.parseColor("#8FD48A")
    private val WARN = Color.parseColor("#E0A35A")
    private val DANGER = Color.parseColor("#E06B6B")

    private lateinit var sidebar: LinearLayout
    private lateinit var scrim: View
    private lateinit var content: LinearLayout
    private lateinit var topBar: LinearLayout
    private lateinit var menuButton: TextView
    private lateinit var pageScroll: ScrollView
    private lateinit var reportCardView: LinearLayout

    private lateinit var heroBadge: TextView
    private lateinit var heroTitle: TextView
    private lateinit var heroDesc: TextView
    private lateinit var startButton: Button
    private lateinit var pauseButton: Button
    private lateinit var stopButton: Button
    private lateinit var scanControls: LinearLayout
    private lateinit var copyButton: Button
    private lateinit var progressBar: ProgressBar
    private lateinit var statusText: TextView
    private lateinit var pathText: TextView
    private lateinit var reportText: TextView

    private lateinit var timeValue: TextView
    private lateinit var speedValue: TextView
    private lateinit var remainingValue: TextView
    private lateinit var matchesValue: TextView
    private lateinit var lastCheckTitle: TextView
    private lateinit var lastCheckSubtitle: TextView
    private lateinit var dateText: TextView
    private lateinit var weakToggle: Switch
    private lateinit var reportWeakToggle: Switch
    private lateinit var openReportButton: Button
    private lateinit var scanPage: ScrollView
    private lateinit var reportPage: ScrollView
    private lateinit var aboutPage: ScrollView

    private val tabViews = mutableListOf<TabViews>()
    private var selectedTab = 0
    private var syncingToggle = false

    private val handler = Handler(Looper.getMainLooper())

    @Volatile
    private var scanRunning = false

    @Volatile
    private var scanCancelled = false

    @Volatile
    private var scanPaused = false

    @Volatile
    private var currentScanPath = ""

    private var scanThread: Thread? = null
    private var lastReport = ""
    private var openedSettingsOnLaunch = false
    private var wideLayout = false
    private var sidebarOpen = false
    private var scanStartedAt = 0L
    private var lastProgressAt = 0L
    private var lastResult: AuditResult? = null
    private var showWeakMatches = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        buildUi()
        configureResponsiveLayout()

        startButton.setOnClickListener { onStartClicked() }
        copyButton.setOnClickListener { copyReport() }

        updatePermissionState()
        if (!hasStorageAccess() && !openedSettingsOnLaunch) {
            openedSettingsOnLaunch = true
            requestStorageAccess()
        }
    }

    override fun onResume() {
        super.onResume()
        if (!scanRunning) {
            updatePermissionState()
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        configureResponsiveLayout()
    }

    override fun onDestroy() {
        scanCancelled = true
        scanThread?.interrupt()
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_READ_STORAGE) {
            updatePermissionState()
        }
    }

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        if (selectedTab != 0) {
            selectTab(0)
        } else {
            super.onBackPressed()
        }
    }

    private fun configureResponsiveLayout() {
        // Phone-first bottom navigation layout is fixed for all screen sizes.
    }

    private fun toggleSidebar() {
        if (wideLayout) return
        sidebarOpen = !sidebarOpen
        sidebar.visibility = if (sidebarOpen) View.VISIBLE else View.GONE
        scrim.visibility = if (sidebarOpen) View.VISIBLE else View.GONE
    }

    private fun closeSidebar() {
        if (wideLayout) return
        sidebarOpen = false
        sidebar.visibility = View.GONE
        scrim.visibility = View.GONE
    }

    private fun buildUi() {
        window.statusBarColor = SIDEBAR_BG
        window.navigationBarColor = SIDEBAR_BG

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(CONTENT_BG)
            layoutParams = ViewGroup.LayoutParams(MATCH_PARENT, MATCH_PARENT)
        }

        topBar = buildTopBar()
        root.addView(
            topBar,
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        )

        val container = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)
            setBackgroundColor(CONTENT_BG)
        }

        scanPage = buildScanPage()
        reportPage = buildReportPage()
        aboutPage = buildAboutPage()
        pageScroll = scanPage

        container.addView(
            scanPage,
            FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)
        )
        container.addView(
            reportPage,
            FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)
        )
        container.addView(
            aboutPage,
            FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)
        )
        reportPage.visibility = View.GONE
        aboutPage.visibility = View.GONE
        root.addView(container)

        root.addView(
            buildBottomBar(),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        )

        setContentView(root)
        selectTab(0)
    }

    private fun buildTopBar(): LinearLayout {
        return LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(11), dp(16), dp(11))
            setBackgroundColor(SIDEBAR_BG)

            addView(
                createBrand(true),
                LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
            )

            addView(
                TextView(this@MainActivity).apply {
                    text = "3.3.3"
                    textSize = 10f
                    typeface = Typeface.DEFAULT_BOLD
                    setTextColor(ACCENT)
                    letterSpacing = 0.08f
                    setPadding(dp(10), dp(5), dp(10), dp(5))
                    background = roundedBg(
                        CARD_BG_ALT,
                        20,
                        1,
                        Color.parseColor("#7FC77A")
                    )
                }
            )
        }
    }

    private fun buildBottomBar(): LinearLayout {
        tabViews.clear()

        return LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(8), dp(6), dp(8), dp(6))
            setBackgroundColor(SIDEBAR_BG)

            addView(
                buildTabItem("▣", "Сканер", 0),
                LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
            )
            addView(
                buildTabItem("▤", "Отчёт", 1),
                LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
            )
            addView(
                buildTabItem("ⓘ", "О сканере", 2),
                LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
            )
        }
    }

    private fun buildTabItem(icon: String, label: String, index: Int): LinearLayout {
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            minimumHeight = dp(56)
            setPadding(dp(4), dp(6), dp(4), dp(6))
            contentDescription = label
            isFocusable = true
            setOnClickListener { selectTab(index) }
        }

        val iconView = TextView(this).apply {
            text = icon
            textSize = 19f
            gravity = Gravity.CENTER
            setTextColor(MUTED)
        }
        val labelView = TextView(this).apply {
            text = label
            textSize = 10f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setTextColor(MUTED)
            setPadding(0, dp(2), 0, 0)
        }

        container.addView(iconView)
        container.addView(labelView)
        tabViews.add(TabViews(container, iconView, labelView))
        return container
    }

    private fun selectTab(index: Int) {
        selectedTab = index
        if (!::scanPage.isInitialized) return

        scanPage.visibility = if (index == 0) View.VISIBLE else View.GONE
        reportPage.visibility = if (index == 1) View.VISIBLE else View.GONE
        aboutPage.visibility = if (index == 2) View.VISIBLE else View.GONE

        tabViews.forEachIndexed { i, tab ->
            val selected = i == index
            val color = if (selected) ACCENT else MUTED
            tab.icon.setTextColor(color)
            tab.label.setTextColor(color)
            tab.container.alpha = if (selected) 1f else 0.82f
            tab.container.background = rippleBg(
                if (selected) {
                    roundedBg(CARD_BG_ALT, 10, 1, Color.parseColor("#325344"))
                } else {
                    roundedBg(Color.TRANSPARENT, 10)
                }
            )
        }
    }

    private fun buildScanPage(): ScrollView {
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(CONTENT_BG)
        }
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(28))
            layoutParams = FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        }
        scroll.addView(page)

        page.addView(
            screenHeader(
                "Сканирование",
                "Проверка следов читов Roblox на этом устройстве."
            )
        )
        page.addView(newSpacer(12))
        page.addView(
            buildHeroCard(),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )
        page.addView(
            buildStatsCard(),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(14)
            }
        )
        page.addView(sectionTitle("Область проверки"))
        page.addView(
            buildScopeList(),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )
        page.addView(
            buildWeakToggleRow(primary = true),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(14)
            }
        )
        page.addView(sectionTitle("Последняя проверка"))
        page.addView(
            buildLastCheckCard(),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )
        return scroll
    }

    private fun buildHeroCard(): LinearLayout {
        val hero = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(16), dp(16), dp(16))
            background = gradientBg(
                CARD_BG,
                Color.parseColor("#14261E"),
                16,
                BORDER
            )
        }

        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val left = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
        }

        heroBadge = TextView(this).apply {
            text = "● ОЖИДАНИЕ"
            textSize = 10f
            setTextColor(ACCENT)
            letterSpacing = 0.05f
        }
        heroTitle = TextView(this).apply {
            text = "Готов к проверке"
            textSize = 25f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(6), 0, dp(6))
        }
        heroDesc = TextView(this).apply {
            text = "Поиск подозрительных программ, скриптов и архивов на устройстве."
            textSize = 12f
            setTextColor(MUTED)
            setLineSpacing(0f, 1.1f)
        }

        left.addView(heroBadge)
        left.addView(heroTitle)
        left.addView(heroDesc)
        top.addView(left)
        top.addView(
            ContourView(this).apply {
                layoutParams = LinearLayout.LayoutParams(dp(88), dp(118))
            }
        )
        hero.addView(top)

        startButton = Button(this).apply {
            text = "▶ Начать проверку"
            isAllCaps = false
            textSize = 14f
            setTextColor(ACCENT_DARK)
            typeface = Typeface.DEFAULT_BOLD
            background = rippleBg(
                roundedBg(ACCENT, 12),
                Color.parseColor("#330B1511")
            )
            setPadding(dp(14), dp(1), dp(14), dp(1))
            minimumHeight = dp(48)
            stateListAnimator = null
        }

        pauseButton = Button(this).apply {
            text = "Ⅱ Пауза"
            isAllCaps = false
            textSize = 13f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            background = rippleBg(roundedBg(CARD_BG_ALT, 12, 1, BORDER))
            setPadding(dp(10), dp(1), dp(10), dp(1))
            minimumHeight = dp(48)
            stateListAnimator = null
            setOnClickListener { togglePause() }
        }

        stopButton = Button(this).apply {
            text = "■ Остановить"
            isAllCaps = false
            textSize = 13f
            setTextColor(ACCENT_DARK)
            typeface = Typeface.DEFAULT_BOLD
            background = rippleBg(
                roundedBg(ACCENT, 12),
                Color.parseColor("#330B1511")
            )
            setPadding(dp(10), dp(1), dp(10), dp(1))
            minimumHeight = dp(48)
            stateListAnimator = null
            setOnClickListener { stopScan() }
        }

        scanControls = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(48)).apply {
                topMargin = dp(14)
            }
            addView(
                pauseButton,
                LinearLayout.LayoutParams(0, dp(48), 1f).apply {
                    rightMargin = dp(8)
                }
            )
            addView(
                stopButton,
                LinearLayout.LayoutParams(0, dp(48), 1f)
            )
        }

        hero.addView(
            startButton,
            LinearLayout.LayoutParams(MATCH_PARENT, dp(48)).apply {
                topMargin = dp(14)
            }
        )
        hero.addView(scanControls)
        return hero
    }

    private fun buildStatsCard(): LinearLayout {
        val stats = card(14)
        val statsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val filesCol = statColumn("Проверено", "0")
        val matchesCol = statColumn("Совпадения", "0")
        val speedCol = statColumn("Скорость", "—")
        val timeCol = statColumn("Время", "—")
        remainingValue = filesCol.second
        matchesValue = matchesCol.second
        speedValue = speedCol.second
        timeValue = timeCol.second
        statsRow.addView(
            filesCol.first,
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
        )
        statsRow.addView(
            matchesCol.first,
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
        )
        statsRow.addView(
            speedCol.first,
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
        )
        statsRow.addView(
            timeCol.first,
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
        )
        stats.addView(statsRow)

        statusText = TextView(this).apply {
            text = "Ожидание запуска"
            textSize = 11f
            setTextColor(MUTED)
            letterSpacing = 0.03f
            setPadding(0, dp(8), 0, 0)
        }
        stats.addView(statusText)

        progressBar = ProgressBar(
            this,
            null,
            android.R.attr.progressBarStyleHorizontal
        ).apply {
            isIndeterminate = true
            indeterminateTintList = ColorStateList.valueOf(ACCENT)
            progressTintList = ColorStateList.valueOf(ACCENT)
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(4)).apply {
                topMargin = dp(9)
                bottomMargin = dp(7)
            }
        }
        stats.addView(progressBar)

        pathText = TextView(this).apply {
            text = "Текущий путь появится во время проверки."
            textSize = 9.5f
            typeface = Typeface.MONOSPACE
            setTextColor(MUTED)
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
        }
        stats.addView(pathText)
        return stats
    }

    private fun buildScopeList(): LinearLayout {
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        list.addView(
            buildScopeRow(
                "⚡",
                "Быстрая",
                "Загрузки, документы, кэш и Roblox",
                selected = true
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(8)
            }
        )
        list.addView(
            buildScopeRow(
                "▣",
                "Вся память",
                "Все файлы на телефоне",
                selected = false
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(8)
            }
        )
        list.addView(
            buildScopeRow(
                "▯",
                "Своя папка",
                "Выбранный каталог и его подпапки",
                selected = false
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(8)
            }
        )
        list.addView(
            buildScopeRow(
                "◈",
                "Один файл",
                "Выбери файл и проверь только его",
                selected = false
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        )
        return list
    }

    private fun buildScopeRow(
        icon: String,
        title: String,
        subtitle: String,
        selected: Boolean
    ): LinearLayout {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(58)
            setPadding(dp(12), dp(9), dp(12), dp(9))
            contentDescription = "$title. $subtitle"
            isFocusable = true
            background = rippleBg(
                if (selected) {
                    roundedBg(Color.parseColor("#1B3025"), 12, 1, Color.parseColor("#7FC77A"))
                } else {
                    roundedBg(CARD_BG, 12, 1, BORDER)
                }
            )
            alpha = if (selected) 1f else 0.78f
            setOnClickListener {
                if (!selected) {
                    Toast.makeText(
                        this@MainActivity,
                        "В этой сборке доступна быстрая проверка.",
                        Toast.LENGTH_SHORT
                    ).show()
                }
            }
        }

        row.addView(
            TextView(this).apply {
                text = icon
                textSize = 18f
                gravity = Gravity.CENTER
                setTextColor(if (selected) ACCENT else MUTED)
                layoutParams = LinearLayout.LayoutParams(dp(30), dp(30))
            }
        )

        val textBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
            setPadding(dp(8), 0, dp(8), 0)
        }
        textBox.addView(
            TextView(this).apply {
                text = title
                textSize = 14f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(TEXT)
            }
        )
        textBox.addView(
            TextView(this).apply {
                text = subtitle
                textSize = 11f
                setTextColor(MUTED)
                setPadding(0, dp(2), 0, 0)
            }
        )
        row.addView(textBox)

        row.addView(
            TextView(this).apply {
                text = if (selected) "✓" else "○"
                textSize = 17f
                setTextColor(if (selected) ACCENT else MUTED)
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(dp(24), dp(24))
            }
        )
        return row
    }

    private fun buildWeakToggleRow(primary: Boolean): LinearLayout {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(9), dp(12), dp(9))
            background = roundedBg(CARD_BG, 12, 1, BORDER)
        }

        val textBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
        }
        textBox.addView(
            TextView(this).apply {
                text = "Показать слабые совпадения"
                textSize = 13f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(TEXT)
            }
        )
        textBox.addView(
            TextView(this).apply {
                text = "Находки с низкой достоверностью"
                textSize = 10f
                setTextColor(MUTED)
                setPadding(0, dp(2), 0, 0)
            }
        )
        row.addView(textBox)

        val toggle = Switch(this).apply {
            isChecked = showWeakMatches
            contentDescription = "Показать слабые совпадения"
            thumbTintList = ColorStateList(
                arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()),
                intArrayOf(ACCENT, MUTED)
            )
            trackTintList = ColorStateList(
                arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()),
                intArrayOf(Color.parseColor("#365343"), BORDER)
            )
            setOnCheckedChangeListener { _, checked ->
                handleWeakToggle(checked, primary)
            }
        }
        if (primary) {
            weakToggle = toggle
        } else {
            reportWeakToggle = toggle
        }
        row.addView(toggle)
        return row
    }

    private fun handleWeakToggle(checked: Boolean, primary: Boolean) {
        if (syncingToggle) return
        syncingToggle = true
        showWeakMatches = checked
        if (primary) {
            if (::reportWeakToggle.isInitialized && reportWeakToggle.isChecked != checked) {
                reportWeakToggle.isChecked = checked
            }
        } else {
            if (::weakToggle.isInitialized && weakToggle.isChecked != checked) {
                weakToggle.isChecked = checked
            }
        }
        syncingToggle = false

        if (!scanRunning) {
            lastResult?.let { applyResultUi(it) }
        }
    }

    private fun buildLastCheckCard(): LinearLayout {
        val cardView = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(11), dp(14), dp(11))
            background = roundedBg(CARD_BG, 14, 1, BORDER)
        }

        cardView.addView(
            TextView(this).apply {
                text = "◷"
                textSize = 19f
                setTextColor(MUTED)
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(dp(34), dp(34))
            }
        )

        val textBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
            setPadding(dp(10), 0, dp(8), 0)
        }
        lastCheckTitle = TextView(this).apply {
            text = "Проверок пока нет"
            textSize = 13f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
        }
        lastCheckSubtitle = TextView(this).apply {
            text = "Здесь появится результат текущего сеанса."
            textSize = 11f
            setTextColor(MUTED)
        }
        textBox.addView(lastCheckTitle)
        textBox.addView(lastCheckSubtitle)
        cardView.addView(textBox)

        openReportButton = Button(this).apply {
            text = "Отчёт"
            isAllCaps = false
            textSize = 12f
            setTextColor(ACCENT)
            typeface = Typeface.DEFAULT_BOLD
            background = rippleBg(roundedBg(Color.TRANSPARENT, 9, 1, BORDER))
            setPadding(dp(12), dp(1), dp(12), dp(1))
            minimumHeight = dp(48)
            stateListAnimator = null
            visibility = View.GONE
            setOnClickListener { selectTab(1) }
        }
        cardView.addView(
            openReportButton,
            LinearLayout.LayoutParams(WRAP_CONTENT, dp(48))
        )
        return cardView
    }

    private fun buildReportPage(): ScrollView {
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(CONTENT_BG)
        }
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(28))
            layoutParams = FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        }
        scroll.addView(page)

        page.addView(
            screenHeader(
                "Отчёт",
                "Находки текущего сеанса проверки."
            )
        )
        page.addView(newSpacer(12))
        page.addView(
            buildWeakToggleRow(primary = false),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )

        val reportCard = card(14)
        reportText = TextView(this).apply {
            text = "Отчёт появится после проверки."
            textSize = 11f
            typeface = Typeface.MONOSPACE
            setTextColor(MUTED)
            setLineSpacing(0f, 1.1f)
        }
        reportCard.addView(reportText)
        page.addView(
            reportCard,
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )

        copyButton = Button(this).apply {
            text = "Скопировать отчёт"
            isAllCaps = false
            textSize = 14f
            setTextColor(ACCENT_DARK)
            typeface = Typeface.DEFAULT_BOLD
            background = rippleBg(
                roundedBg(ACCENT, 12),
                Color.parseColor("#330B1511")
            )
            setPadding(dp(14), dp(1), dp(14), dp(1))
            minimumHeight = dp(48)
            stateListAnimator = null
            isEnabled = false
            alpha = 0.45f
        }
        page.addView(
            copyButton,
            LinearLayout.LayoutParams(MATCH_PARENT, dp(48))
        )
        return scroll
    }

    private fun buildAboutPage(): ScrollView {
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(CONTENT_BG)
        }
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(28))
            layoutParams = FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        }
        scroll.addView(page)

        page.addView(
            screenHeader(
                "О сканере",
                "Trace 3.3.3 · Android"
            )
        )
        page.addView(newSpacer(12))

        page.addView(
            buildInfoCard(
                "▣",
                "Что это",
                "Локальная read-only проверка Android-устройства: файлы, папки, PE-файлы EXE/DLL, скрипты Lua/Luau, JSON-конфигурации и установленные пакеты. Без root, без изменения файлов и без сети."
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )
        page.addView(
            buildInfoCard(
                "✓",
                "Что работает",
                "Глубокий детект, оценки 0–100, эвристики Xeno, Solara, Wave, Swift, Delta, Matcha, Summit X, Fluxus, JJSploit, KRNL и Synapse, пауза/остановка, текущий путь, 4 области проверки, слабые совпадения, фильтры и защита от самодетекта."
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )
        page.addView(
            buildInfoCard(
                "⚠",
                "Ограничения Android",
                "История браузеров и реестр Windows напрямую недоступны без root. Обходные пути: общая память, корзины .Trash/\$RECYCLE.BIN, Windows-файлы на SD/USB и установленные пакеты; для полного ShellBags нужен отдельный парсер."
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                bottomMargin = dp(12)
            }
        )
        page.addView(
            buildInfoCard(
                "ⓘ",
                "Версия",
                "TRACE 3.3.3 · телефонный интерфейс с нижней навигацией, отдельными вкладками отчёта и информации."
            ),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        )
        return scroll
    }

    private fun buildInfoCard(icon: String, title: String, body: String): LinearLayout {
        val cardView = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(14), dp(14), dp(14), dp(14))
            background = roundedBg(CARD_BG, 14, 1, BORDER)
        }
        cardView.addView(
            TextView(this).apply {
                text = icon
                textSize = 18f
                setTextColor(ACCENT)
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(dp(28), dp(28))
            }
        )
        val textBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
            setPadding(dp(10), 0, 0, 0)
        }
        textBox.addView(
            TextView(this).apply {
                text = title
                textSize = 14f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(TEXT)
            }
        )
        textBox.addView(
            TextView(this).apply {
                text = body
                textSize = 12f
                setTextColor(MUTED)
                setLineSpacing(0f, 1.15f)
                setPadding(0, dp(5), 0, 0)
            }
        )
        cardView.addView(textBox)
        return cardView
    }

    private fun screenHeader(title: String, subtitle: String): LinearLayout {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.TOP
        }
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        box.addView(
            TextView(this).apply {
                text = title
                textSize = 28f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(TEXT)
            }
        )
        box.addView(
            TextView(this).apply {
                text = subtitle
                textSize = 12f
                setTextColor(MUTED)
                setPadding(0, dp(4), 0, 0)
            }
        )
        row.addView(
            box,
            LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)
        )
        row.addView(
            TextView(this).apply {
                text = currentDateLabel()
                textSize = 10f
                setTextColor(MUTED)
                letterSpacing = 0.04f
                setPadding(0, dp(4), 0, 0)
            }
        )
        return row
    }

    private fun sectionTitle(title: String): TextView {
        return TextView(this).apply {
            text = title
            textSize = 18f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(TEXT)
            setPadding(0, dp(2), 0, dp(8))
        }
    }

    private fun newSpacer(heightDp: Int): View {
        return View(this).apply {
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(heightDp))
        }
    }

    private fun buildLegacyUi() {
        window.statusBarColor = SIDEBAR_BG
        window.navigationBarColor = SIDEBAR_BG

        val root = FrameLayout(this).apply {
            setBackgroundColor(BG)
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(CONTENT_BG)
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        }
        root.addView(content)

        scrim = View(this).apply {
            setBackgroundColor(Color.parseColor("#99000000"))
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
            setOnClickListener { closeSidebar() }
        }
        root.addView(scrim)

        sidebar = buildSidebar()
        root.addView(sidebar)

        topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(10), dp(16), dp(10))
            setBackgroundColor(SIDEBAR_BG)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        }

        topBar.addView(
            createBrand(true),
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )

        menuButton = TextView(this).apply {
            text = "☰"
            textSize = 22f
            setTextColor(TEXT)
            gravity = Gravity.CENTER
            setPadding(dp(10), dp(6), dp(10), dp(6))
            setOnClickListener { toggleSidebar() }
        }
        topBar.addView(menuButton)
        content.addView(topBar)

        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isFillViewport = true
        }
        pageScroll = scroll

        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(24))
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT
            )
        }
        scroll.addView(page)
        content.addView(scroll)

        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val titleBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        val title = TextView(this).apply {
            text = "Сканирование"
            textSize = 26f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
        }
        val subtitle = TextView(this).apply {
            text = "Проверка следов читов Roblox на этом устройстве."
            textSize = 12f
            setTextColor(MUTED)
        }
        titleBox.addView(title)
        titleBox.addView(subtitle)
        headerRow.addView(
            titleBox,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )

        dateText = TextView(this).apply {
            text = currentDateLabel()
            textSize = 10f
            setTextColor(MUTED)
            letterSpacing = 0.04f
        }
        headerRow.addView(dateText)
        page.addView(headerRow)

        page.addView(
            View(this),
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(12))
        )

        val hero = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(16), dp(12), dp(16))
            background = gradientBg(CARD_BG, Color.parseColor("#14261E"), 14, BORDER)
        }

        val heroLeft = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }

        heroBadge = TextView(this).apply {
            text = "● ОЖИДАНИЕ"
            textSize = 10f
            setTextColor(ACCENT)
            letterSpacing = 0.05f
        }
        heroTitle = TextView(this).apply {
            text = "Готов к проверке"
            textSize = 24f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(6), 0, dp(6))
        }
        heroDesc = TextView(this).apply {
            text = "Поиск подозрительных программ, скриптов и архивов на устройстве."
            textSize = 12f
            setTextColor(MUTED)
            setLineSpacing(0f, 1.1f)
        }
        startButton = Button(this).apply {
            text = "▶ Начать проверку"
            isAllCaps = false
            textSize = 13f
            setTextColor(ACCENT_DARK)
            typeface = Typeface.DEFAULT_BOLD
            background = roundedBg(ACCENT, 9)
            setPadding(dp(14), dp(1), dp(14), dp(1))
            minimumHeight = dp(40)
            stateListAnimator = null
        }

        heroLeft.addView(heroBadge)
        heroLeft.addView(heroTitle)
        heroLeft.addView(heroDesc)
        heroLeft.addView(
            startButton,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                dp(40)
            ).apply { topMargin = dp(12) }
        )
        hero.addView(heroLeft)

        val contour = ContourView(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(110), dp(140))
        }
        hero.addView(contour)
        addCard(page, hero, 12)

        val stats = card(14)
        val statsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val timeCol = statColumn("Время", "—")
        val speedCol = statColumn("Скорость", "—")
        val remainingCol = statColumn("Осталось", "—")
        timeValue = timeCol.second
        speedValue = speedCol.second
        remainingValue = remainingCol.second
        statsRow.addView(
            timeCol.first,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )
        statsRow.addView(
            speedCol.first,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )
        statsRow.addView(
            remainingCol.first,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )
        stats.addView(statsRow)

        progressBar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            isIndeterminate = true
            indeterminateTintList = ColorStateList.valueOf(ACCENT)
            progressTintList = ColorStateList.valueOf(ACCENT)
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(3)
            ).apply {
                topMargin = dp(10)
                bottomMargin = dp(8)
            }
        }
        stats.addView(progressBar)

        statusText = TextView(this).apply {
            text = "Ожидание запуска"
            textSize = 11f
            setTextColor(MUTED)
            letterSpacing = 0.03f
        }
        stats.addView(statusText)
        addCard(page, stats, 14)

        val scopeTitle = TextView(this).apply {
            text = "Область проверки"
            textSize = 17f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(4), 0, dp(8))
        }
        page.addView(scopeTitle)

        val scopeRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
        }
        scopeRow.addView(
            scopeCard("⚡", "Быстрая", "Загрузки, документы, кэш и Roblox", true),
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                rightMargin = dp(8)
            }
        )
        scopeRow.addView(
            scopeCard("▣", "Вся память", "Все файлы на телефоне", false),
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                rightMargin = dp(8)
            }
        )
        scopeRow.addView(
            scopeCard("▯", "Своя папка", "Выбранный каталог и его подпапки", false),
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )
        page.addView(scopeRow)

        val weakRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(10), dp(6), dp(10), dp(6))
            setBackground(roundedBg(Color.parseColor("#0F1A15"), 8, 1, BORDER))
        }
        weakToggle = Switch(this).apply {
            text = "Показать слабые совпадения"
            textSize = 11f
            setTextColor(MUTED)
            isChecked = showWeakMatches
            thumbTintList = ColorStateList(
                arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()),
                intArrayOf(ACCENT, MUTED)
            )
            trackTintList = ColorStateList(
                arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()),
                intArrayOf(Color.parseColor("#365343"), BORDER)
            )
            setOnCheckedChangeListener { _, checked ->
                showWeakMatches = checked
                lastResult?.let { applyResultUi(it) }
            }
        }
        weakRow.addView(
            weakToggle,
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        )
        page.addView(weakRow)

        val lastTitle = TextView(this).apply {
            text = "Последняя проверка"
            textSize = 17f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(14), 0, dp(8))
        }
        page.addView(lastTitle)

        val lastCard = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(12), dp(14), dp(12))
            background = roundedBg(CARD_BG, 10, 1, BORDER)
        }

        val clockIcon = TextView(this).apply {
            text = "◷"
            textSize = 18f
            setTextColor(MUTED)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(dp(34), dp(34))
        }
        lastCard.addView(clockIcon)

        val lastTextBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            setPadding(dp(8), 0, 0, 0)
        }
        lastCheckTitle = TextView(this).apply {
            text = "Проверок пока нет"
            textSize = 13f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
        }
        lastCheckSubtitle = TextView(this).apply {
            text = "Здесь появится результат текущего сеанса."
            textSize = 11f
            setTextColor(MUTED)
        }
        lastTextBox.addView(lastCheckTitle)
        lastTextBox.addView(lastCheckSubtitle)
        lastCard.addView(lastTextBox)
        addCard(page, lastCard, 14)

        val reportCard = card(14)
        reportCardView = reportCard

        val reportHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val reportTitle = TextView(this).apply {
            text = "Отчёт"
            textSize = 17f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
        }
        reportHeader.addView(
            reportTitle,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )

        copyButton = Button(this).apply {
            text = "Скопировать отчёт"
            isAllCaps = false
            textSize = 12f
            setTextColor(ACCENT)
            typeface = Typeface.DEFAULT_BOLD
            background = roundedBg(Color.TRANSPARENT, 8, 1, BORDER)
            setPadding(dp(12), dp(1), dp(12), dp(1))
            minimumHeight = dp(36)
            stateListAnimator = null
            isEnabled = false
            alpha = 0.45f
        }
        reportHeader.addView(
            copyButton,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                dp(36)
            )
        )
        reportCard.addView(reportHeader)

        val reportScroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(180)
            ).apply { topMargin = dp(10) }
            background = roundedBg(CARD_BG_DEEP, 8, 1, BORDER)
            setPadding(dp(10), dp(10), dp(10), dp(10))
            isNestedScrollingEnabled = true
        }
        reportText = TextView(this).apply {
            text = "Отчёт появится здесь."
            textSize = 11f
            typeface = Typeface.MONOSPACE
            setTextColor(MUTED)
            setLineSpacing(0f, 1.1f)
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT
            )
        }
        reportScroll.addView(reportText)
        reportCard.addView(reportScroll)
        addCard(page, reportCard, 14)

        setContentView(root)
    }

    private fun buildSidebar(): LinearLayout {
        val sb = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(SIDEBAR_BG)
            setPadding(dp(12), dp(14), dp(12), dp(12))
            layoutParams = FrameLayout.LayoutParams(
                dp(210),
                FrameLayout.LayoutParams.MATCH_PARENT,
                Gravity.START
            )
            visibility = View.GONE
            elevation = dpF(8f)
        }

        sb.addView(
            createBrand(false),
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )
        sb.addView(
            View(this),
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(18))
        )

        val menuScroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isFillViewport = true
        }
        val menuList = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT
            )
        }

        val items = listOf(
            "▣  Сканер" to "scan",
            "▤  Результаты" to "results",
            "⌕  Поиск файлов" to "search",
            "▥  База SHA-256" to "sha",
            "▸  Everything" to "everything",
            "◷  История" to "history",
            "ⓘ  О сканере" to "about",
            "◉  Пульт" to "pult",
            "⚙  Диагностика" to "diag"
        )
        for ((label, id) in items) {
            val item = TextView(this).apply {
                text = label
                textSize = 11.5f
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(10), dp(9), dp(10), dp(9))
                setTextColor(if (id == "scan") ACCENT else MUTED)
                background = if (id == "scan") {
                    roundedBg(CARD_BG_ALT, 8, 1, Color.parseColor("#7FC77A"))
                } else {
                    null
                }
                setOnClickListener { onMenuItem(id) }
            }
            menuList.addView(
                item,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { bottomMargin = dp(2) }
            )
        }
        menuScroll.addView(menuList)
        sb.addView(menuScroll)

        val footer = TextView(this).apply {
            text = "●  Локальный режим"
            textSize = 9f
            setTextColor(MUTED)
            setPadding(dp(8), dp(10), dp(8), 0)
        }
        sb.addView(footer)
        return sb
    }

    private fun createBrand(compact: Boolean): LinearLayout {
        val brand = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val logoSize = if (compact) 30 else 38
        val logo = TextView(this).apply {
            text = "//"
            textSize = if (compact) 15f else 18f
            setTextColor(ACCENT_DARK)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            background = roundedBg(ACCENT, 8)
            layoutParams = LinearLayout.LayoutParams(dp(logoSize), dp(logoSize))
        }
        brand.addView(logo)

        val texts = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(8), 0, 0, 0)
        }
        val name = TextView(this).apply {
            text = "TRACE"
            textSize = if (compact) 14f else 17f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            letterSpacing = 0.06f
        }
        val sub = TextView(this).apply {
            text = "ROBLOX SCANNER"
            textSize = if (compact) 6f else 7f
            setTextColor(MUTED)
            letterSpacing = 0.16f
        }
        texts.addView(name)
        texts.addView(sub)
        brand.addView(texts)
        return brand
    }

    private fun scopeCard(
        icon: String,
        title: String,
        subtitle: String,
        selected: Boolean
    ): LinearLayout {
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(10), dp(10), dp(10), dp(10))
            background = if (selected) {
                roundedBg(Color.parseColor("#1B3025"), 10, 1, Color.parseColor("#7FC77A"))
            } else {
                roundedBg(CARD_BG, 10, 1, BORDER)
            }
            alpha = if (selected) 1f else 0.72f
            setOnClickListener {
                if (!selected) {
                    Toast.makeText(
                        this@MainActivity,
                        "В этой версии доступна быстрая проверка.",
                        Toast.LENGTH_SHORT
                    ).show()
                }
            }
        }

        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val iconView = TextView(this).apply {
            text = icon
            textSize = 15f
            setTextColor(if (selected) ACCENT else MUTED)
        }
        val check = TextView(this).apply {
            text = if (selected) "✓" else "○"
            textSize = 12f
            setTextColor(if (selected) ACCENT else MUTED)
            gravity = Gravity.END
        }
        top.addView(
            iconView,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )
        top.addView(check)
        card.addView(top)

        val titleView = TextView(this).apply {
            text = title
            textSize = 12f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(8), 0, dp(2))
        }
        card.addView(titleView)

        val subView = TextView(this).apply {
            text = subtitle
            textSize = 9.5f
            setTextColor(MUTED)
            setLineSpacing(0f, 1.05f)
        }
        card.addView(subView)
        return card
    }

    private fun toggleChip(text: String, on: Boolean): LinearLayout {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(8), dp(6), dp(8), dp(6))
            background = roundedBg(Color.parseColor("#0F1A15"), 8, 1, BORDER)
        }
        val dot = TextView(this).apply {
            this.text = "●"
            textSize = 9f
            setTextColor(if (on) ACCENT else MUTED)
        }
        val label = TextView(this).apply {
            this.text = text
            textSize = 10f
            setTextColor(MUTED)
            setPadding(dp(6), 0, 0, 0)
        }
        row.addView(dot)
        row.addView(label)
        return row
    }

    private fun statColumn(label: String, value: String): Pair<LinearLayout, TextView> {
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        val labelView = TextView(this).apply {
            text = label
            textSize = 10f
            setTextColor(MUTED)
        }
        val valueView = TextView(this).apply {
            text = value
            textSize = 16f
            setTextColor(TEXT)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(4), 0, 0)
        }
        col.addView(labelView)
        col.addView(valueView)
        return Pair(col, valueView)
    }

    private fun card(padding: Int = 14): LinearLayout {
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(padding), dp(padding), dp(padding), dp(padding))
            background = roundedBg(CARD_BG, 10, 1, BORDER)
        }
    }

    private fun addCard(parent: LinearLayout, view: View, bottom: Int = 12) {
        parent.addView(
            view,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(bottom) }
        )
    }

    private fun rippleBg(
        content: GradientDrawable,
        rippleColor: Int = Color.parseColor("#33FFFFFF")
    ): RippleDrawable {
        return RippleDrawable(ColorStateList.valueOf(rippleColor), content, null)
    }

    private fun roundedBg(
        fill: Int,
        radiusDp: Int,
        strokeDp: Int = 0,
        strokeColor: Int = fill
    ): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(radiusDp).toFloat()
            setColor(fill)
            if (strokeDp > 0) {
                setStroke(dp(strokeDp), strokeColor)
            }
        }
    }

    private fun gradientBg(
        start: Int,
        end: Int,
        radiusDp: Int,
        strokeColor: Int
    ): GradientDrawable {
        return GradientDrawable(
            GradientDrawable.Orientation.LEFT_RIGHT,
            intArrayOf(start, end)
        ).apply {
            cornerRadius = dp(radiusDp).toFloat()
            setStroke(dp(1), strokeColor)
        }
    }

    private fun dp(value: Int): Int {
        return (value * resources.displayMetrics.density).toInt()
    }

    private fun dpF(value: Float): Float {
        return value * resources.displayMetrics.density
    }

    private fun currentDateLabel(): String {
        val c = Calendar.getInstance()
        val months = arrayOf(
            "ЯНВ", "ФЕВ", "МАР", "АПР", "МАЙ", "ИЮН",
            "ИЮЛ", "АВГ", "СЕН", "ОКТ", "НОЯ", "ДЕК"
        )
        return String.format(
            Locale.ROOT,
            "%02d %s · %02d:%02d",
            c.get(Calendar.DAY_OF_MONTH),
            months[c.get(Calendar.MONTH)],
            c.get(Calendar.HOUR_OF_DAY),
            c.get(Calendar.MINUTE)
        )
    }

    private fun formatDuration(ms: Long): String {
        val total = ms / 1000L
        val h = total / 3600L
        val m = (total % 3600L) / 60L
        val s = total % 60L
        return if (h > 0L) {
            String.format(Locale.ROOT, "%d:%02d:%02d", h, m, s)
        } else {
            String.format(Locale.ROOT, "%02d:%02d", m, s)
        }
    }

    private fun hasStorageAccess(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }
    }

    private fun updatePermissionState() {
        if (scanRunning) return

        if (hasStorageAccess()) {
            val last = lastResult
            if (last != null) {
                applyResultUi(last)
            } else {
                resetReadyUi()
            }
        } else {
            applyNoAccessUi()
        }
    }

    private fun resetReadyUi() {
        startButton.isEnabled = true
        startButton.text = "▶ Начать проверку"
        startButton.alpha = 1f
        setScanControls(false)
        copyButton.isEnabled = false
        copyButton.alpha = 0.45f
        progressBar.visibility = View.GONE

        heroBadge.text = "● ОЖИДАНИЕ"
        heroBadge.setTextColor(ACCENT)
        heroTitle.text = "Готов к проверке"
        heroTitle.setTextColor(TEXT)
        heroDesc.text = "Поиск подозрительных программ, скриптов и архивов на устройстве."
        heroDesc.setTextColor(MUTED)

        statusText.text = "Ожидание запуска"
        statusText.setTextColor(MUTED)

        timeValue.text = "—"
        speedValue.text = "—"
        remainingValue.text = "0"
        matchesValue.text = "0"
        pathText.text = "Текущий путь появится во время проверки."

        lastCheckTitle.text = "Проверок пока нет"
        lastCheckTitle.setTextColor(TEXT)
        lastCheckSubtitle.text = "Здесь появится результат текущего сеанса."
        openReportButton.visibility = View.GONE

        lastReport = ""
        reportText.text = "Отчёт появится после проверки."
        reportText.setTextColor(MUTED)
    }

    private fun applyNoAccessUi() {
        startButton.isEnabled = true
        startButton.text = "▶ Начать проверку"
        startButton.alpha = 1f
        setScanControls(false)
        progressBar.visibility = View.GONE
        pathText.text = "Доступ к файлам не выдан."

        heroBadge.text = "● НЕТ ДОСТУПА"
        heroBadge.setTextColor(WARN)
        heroTitle.text = "Нужен доступ к файлам"
        heroTitle.setTextColor(TEXT)
        heroDesc.text = "Выдай доступ ко всем файлам в системных настройках и вернись."
        heroDesc.setTextColor(MUTED)

        statusText.text = "Доступ не выдан"
        statusText.setTextColor(WARN)
    }

    private fun applyResultUi(result: AuditResult) {
        scanRunning = false
        scanPaused = false
        lastResult = result
        openReportButton.visibility = View.VISIBLE
        setScanControls(false)

        val report = formatReport(result)
        lastReport = report
        reportText.text = report

        val visibleFiles = result.fileMatches.filter {
            showWeakMatches || it.score >= STRONG_SCORE
        }
        val visiblePackages = result.packageMatches.filter {
            showWeakMatches || it.score >= STRONG_SCORE
        }
        val visibleCount = visibleFiles.size + visiblePackages.size
        val hiddenCount = (result.fileMatches.size - visibleFiles.size) +
            (result.packageMatches.size - visiblePackages.size)

        val hasMatches = visibleCount > 0
        val hasErrors = result.errors > 0

        val color = when {
            hasMatches -> DANGER
            hasErrors -> WARN
            hiddenCount > 0 -> WARN
            else -> OK
        }

        reportText.setTextColor(color)
        heroBadge.setTextColor(color)
        statusText.setTextColor(color)
        lastCheckTitle.setTextColor(color)

        heroBadge.text = when {
            hasMatches -> "● НАЙДЕНО"
            hasErrors -> "● ОШИБКА"
            hiddenCount > 0 -> "● СЛАБЫЕ СКРЫТЫ"
            else -> "● ГОТОВО"
        }
        heroTitle.setTextColor(TEXT)
        heroTitle.text = when {
            hasMatches -> "Найдены совпадения"
            hasErrors -> "Есть ошибки доступа"
            hiddenCount > 0 -> "Сильных совпадений нет"
            else -> "Чисто"
        }
        heroDesc.setTextColor(MUTED)
        heroDesc.text = when {
            hasMatches -> "Открой вкладку «Отчёт»: оценки достоверности и признаки."
            hasErrors -> "Совпадений нет, но часть папок недоступна."
            hiddenCount > 0 -> "Слабых совпадений скрыто: $hiddenCount. Включи переключатель, чтобы увидеть."
            else -> "Совпадений не найдено. Отчёт ниже."
        }

        statusText.text = when {
            hasMatches -> "Завершено: найдены совпадения"
            hasErrors -> "Завершено: ошибки доступа"
            hiddenCount > 0 -> "Завершено: слабые совпадения скрыты"
            else -> "Завершено: чисто"
        }

        val elapsed = result.elapsedMs.coerceAtLeast(1L)
        val speed = if (result.elapsedMs > 0L) {
            result.filesScanned * 1000L / elapsed
        } else {
            0L
        }
        timeValue.text = formatDuration(result.elapsedMs)
        speedValue.text = "$speed ф/с"
        remainingValue.text = result.filesScanned.toString()
        matchesValue.text = visibleCount.toString()
        pathText.text = "Завершено: ${result.rootPath}"

        lastCheckTitle.text = when {
            hasMatches -> "Найдено: $visibleCount"
            hiddenCount > 0 -> "Слабые скрыты: $hiddenCount"
            hasErrors -> "Ошибки доступа"
            else -> "Чисто"
        }
        lastCheckSubtitle.text = buildString {
            append("Проверено ${result.filesScanned} файлов и ${result.dirsScanned} папок.")
            if (hiddenCount > 0) append(" Слабых: $hiddenCount.")
        }

        progressBar.visibility = View.GONE
        startButton.isEnabled = true
        startButton.text = "▶ Начать проверку"
        startButton.alpha = 1f
        copyButton.isEnabled = true
        copyButton.alpha = 1f
    }

    private fun requestStorageAccess() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val appSettings = Intent(
                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                Uri.parse("package:$packageName")
            )
            try {
                startActivity(appSettings)
            } catch (e: Exception) {
                try {
                    startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                } catch (e2: Exception) {
                    statusText.text = "Не удалось открыть настройки доступа к файлам."
                    statusText.setTextColor(DANGER)
                }
            }
        } else {
            requestPermissions(
                arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE),
                REQUEST_READ_STORAGE
            )
        }
    }

    private fun onStartClicked() {
        if (scanRunning) return

        if (!hasStorageAccess()) {
            statusText.text = "Нужен доступ к файлам. Открываю настройки…"
            statusText.setTextColor(WARN)
            requestStorageAccess()
            return
        }

        startScan()
    }

    private fun setScanControls(scanning: Boolean) {
        startButton.visibility = if (scanning) View.GONE else View.VISIBLE
        scanControls.visibility = if (scanning) View.VISIBLE else View.GONE
        pauseButton.text = "Ⅱ Пауза"
    }

    private fun togglePause() {
        if (!scanRunning) return
        scanPaused = !scanPaused
        if (scanPaused) {
            pauseButton.text = "▶ Продолжить"
            statusText.text = "Пауза"
            statusText.setTextColor(WARN)
        } else {
            pauseButton.text = "Ⅱ Пауза"
            statusText.text = "Продолжение проверки…"
            statusText.setTextColor(MUTED)
        }
    }

    private fun stopScan() {
        if (!scanRunning) return
        scanCancelled = true
        scanPaused = false
        scanRunning = false
        scanThread?.interrupt()

        startButton.isEnabled = true
        startButton.text = "▶ Начать проверку"
        startButton.alpha = 1f
        openReportButton.visibility = View.GONE
        lastReport = ""
        reportText.text = "Сканирование остановлено."
        reportText.setTextColor(MUTED)
        copyButton.isEnabled = false
        copyButton.alpha = 0.45f
        progressBar.visibility = View.GONE
        setScanControls(false)

        heroBadge.text = "● ОСТАНОВЛЕНО"
        heroBadge.setTextColor(WARN)
        heroTitle.text = "Проверка остановлена"
        heroTitle.setTextColor(TEXT)
        heroDesc.text = "Можно запустить проверку заново."
        heroDesc.setTextColor(MUTED)

        statusText.text = "Остановлено"
        statusText.setTextColor(WARN)
        pathText.text = "Сканирование остановлено пользователем."
        lastCheckTitle.text = "Остановлено"
        lastCheckTitle.setTextColor(WARN)
        lastCheckSubtitle.text = "Проверка прервана пользователем."
    }

    private fun waitIfPaused() {
        while (scanPaused && !scanCancelled) {
            try {
                Thread.sleep(80)
            } catch (e: InterruptedException) {
                break
            }
        }
    }

    private fun startScan() {
        scanRunning = true
        scanCancelled = false
        scanPaused = false
        currentScanPath = ""
        lastReport = ""
        lastResult = null
        scanStartedAt = System.currentTimeMillis()
        lastProgressAt = scanStartedAt

        setScanControls(true)
        copyButton.isEnabled = false
        copyButton.alpha = 0.45f
        progressBar.visibility = View.VISIBLE

        heroBadge.text = "● ПРОВЕРКА"
        heroBadge.setTextColor(ACCENT)
        heroTitle.text = "Идёт проверка"
        heroTitle.setTextColor(TEXT)
        heroDesc.text = "Сверяем содержимое файлов с сигнатурами и правилами Trace."
        heroDesc.setTextColor(MUTED)

        timeValue.text = "00:00"
        speedValue.text = "0 ф/с"
        remainingValue.text = "0"
        matchesValue.text = "0"
        statusText.text = "Обход и проверка"
        statusText.setTextColor(MUTED)
        pathText.text = "Проверка пакетов и файлов…"

        lastCheckTitle.text = "Идёт проверка"
        lastCheckTitle.setTextColor(TEXT)
        lastCheckSubtitle.text = "Результат появится после завершения."
        openReportButton.visibility = View.GONE

        reportText.text = "Идёт сканирование…"
        reportText.setTextColor(MUTED)

        scanThread = Thread {
            val result = try {
                runAudit()
            } catch (e: Exception) {
                AuditResult(
                    rootPath = "ошибка",
                    filesScanned = 0L,
                    dirsScanned = 0L,
                    skippedDirs = 0L,
                    errors = 1L,
                    elapsedMs = (System.currentTimeMillis() - scanStartedAt).coerceAtLeast(0L),
                    fileMatches = emptyList(),
                    packageMatches = emptyList()
                )
            }

            if (scanCancelled) return@Thread

            handler.post {
                if (isFinishing || isDestroyed) return@post
                if (!scanRunning) return@post
                applyResultUi(result)
                selectTab(1)
            }
        }.apply { start() }
    }

    @Suppress("DEPRECATION")
    private fun runAudit(): AuditResult {
        val fileMatches = mutableListOf<FileMatch>()
        val packageMatches = mutableListOf<PackageMatch>()

        var filesScanned = 0L
        var dirsScanned = 0L
        var skippedDirs = 0L
        var errors = 0L

        fun reportProgress() {
            val now = System.currentTimeMillis()
            if (now - lastProgressAt < 200L) return
            lastProgressAt = now

            val files = filesScanned
            val dirs = dirsScanned
            val found = fileMatches.size + packageMatches.size
            val elapsed = (now - scanStartedAt).coerceAtLeast(1L)
            val speed = files * 1000L / elapsed
            val path = currentScanPath

            handler.post {
                if (!scanCancelled && scanRunning) {
                    timeValue.text = formatDuration(elapsed)
                    speedValue.text = "$speed ф/с"
                    remainingValue.text = files.toString()
                    matchesValue.text = found.toString()
                    if (!scanPaused) {
                        statusText.text = "Обход и проверка"
                        statusText.setTextColor(MUTED)
                    }
                    pathText.text = path.ifEmpty { "Обход памяти устройства…" }
                }
            }
        }

        try {
            val pm = packageManager
            val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(0))
            } else {
                pm.getInstalledPackages(0)
            }

            for (pkg in packages) {
                if (scanPaused) waitIfPaused()
                if (scanCancelled) break

                try {
                    val packageName = pkg.packageName ?: continue
                    if (packageName == this.packageName) continue

                    val label = try {
                        val appInfo = pkg.applicationInfo
                        if (appInfo == null) {
                            packageName
                        } else {
                            pm.getApplicationLabel(appInfo).toString()
                        }
                    } catch (e: Exception) {
                        packageName
                    }

                    val analysis = analyzePackage(packageName, label)
                    if (analysis.first > 0) {
                        packageMatches.add(
                            PackageMatch(
                                packageName = packageName,
                                label = label,
                                score = analysis.first.coerceIn(0, 100),
                                reasons = analysis.second
                            )
                        )
                    }
                } catch (e: Exception) {
                    errors++
                }
            }
        } catch (e: Exception) {
            errors++
        }

        val root = Environment.getExternalStorageDirectory()
        if (root == null || !root.exists() || !root.canRead()) {
            errors++
        } else {
            val queue = ArrayDeque<File>()
            queue.add(root)

            val skippedPaths = listOf(
                File(root, "Android/data").absolutePath,
                File(root, "Android/obb").absolutePath
            )

            while (queue.isNotEmpty() && !scanCancelled) {
                if (scanPaused) waitIfPaused()
                if (scanCancelled) break

                val dir = queue.removeFirst()
                val dirPath = dir.absolutePath
                currentScanPath = dirPath

                if (isSkippedPath(dirPath, skippedPaths)) {
                    skippedDirs++
                    continue
                }

                dirsScanned++
                analyzeDirectoryName(dir.name, dirPath)?.let { fileMatches.add(it) }

                val children = try {
                    dir.listFiles()
                } catch (e: SecurityException) {
                    null
                }

                if (children == null) {
                    skippedDirs++
                    errors++
                    continue
                }

                for (child in children) {
                    if (scanPaused) waitIfPaused()
                    if (scanCancelled) break

                    try {
                        val childPath = child.absolutePath
                        currentScanPath = childPath

                        if (child.isDirectory) {
                            if (isSkippedPath(childPath, skippedPaths)) {
                                skippedDirs++
                            } else {
                                queue.add(child)
                            }
                        } else {
                            filesScanned++
                            analyzeFile(child)?.let { fileMatches.add(it) }
                        }
                    } catch (e: SecurityException) {
                        errors++
                    }
                }

                reportProgress()
            }
        }

        return AuditResult(
            rootPath = root?.absolutePath ?: "недоступно",
            filesScanned = filesScanned,
            dirsScanned = dirsScanned,
            skippedDirs = skippedDirs,
            errors = errors,
            elapsedMs = (System.currentTimeMillis() - scanStartedAt).coerceAtLeast(0L),
            fileMatches = fileMatches.sortedWith(
                compareByDescending<FileMatch> { it.score }
                    .thenBy { it.path.lowercase(Locale.ROOT) }
            ),
            packageMatches = packageMatches.sortedWith(
                compareByDescending<PackageMatch> { it.score }
                    .thenBy { it.packageName.lowercase(Locale.ROOT) }
            )
        )
    }

    private fun isSkippedPath(path: String, skippedPaths: List<String>): Boolean {
        for (skip in skippedPaths) {
            if (path == skip || path.startsWith("$skip${File.separator}")) {
                return true
            }
        }
        return false
    }

    private fun analyzeDirectoryName(name: String, path: String): FileMatch? {
        if (isSelfArtifact(File(path))) return null

        val result = scoreName(name)
        if (result.first <= 0) return null
        return FileMatch(
            path = path,
            score = result.first.coerceIn(0, 100),
            category = "Папка",
            reasons = result.second
        )
    }

    private fun analyzeFile(file: File): FileMatch? {
        if (isSelfArtifact(file)) return null

        val ext = file.extension.lowercase(Locale.ROOT)
        val nameScore = scoreName(file.name)
        var score = nameScore.first
        val reasons = linkedSetOf<String>()
        reasons.addAll(nameScore.second)
        var category = "Файл"

        when (ext) {
            "exe", "dll", "dylib", "so" -> {
                category = if (ext == "exe" || ext == "dll") "PE" else "Библиотека"
                val pe = analyzePe(file)
                score += pe.score
                reasons.addAll(pe.reasons)
            }
            "lua", "luau" -> {
                category = if (ext == "luau") "Luau" else "Lua"
                val bytes = readPrefix(file, 512 * 1024)
                if (bytes != null) {
                    val text = String(bytes, Charsets.UTF_8)
                    val textScore = scoreText(text, TEXT_PATTERNS, category)
                    score += textScore.first
                    reasons.addAll(textScore.second)
                    val lower = text.lowercase(Locale.ROOT)
                    if (lower.contains("\u001blua") || lower.contains("luau")) {
                        score += 12
                        reasons.add("Lua/Luau: байткод или окружение")
                    }
                    if (lower.split("\\x").size > 40) {
                        score += 12
                        reasons.add("Обфускация Lua (много \\x-последовательностей)")
                    }
                }
            }
            "json" -> {
                category = "JSON"
                val bytes = readPrefix(file, 512 * 1024)
                if (bytes != null) {
                    val text = String(bytes, Charsets.UTF_8)
                    val jsonScore = scoreJson(text)
                    score += jsonScore.first
                    reasons.addAll(jsonScore.second)
                }
            }
            "ipa", "apk", "zip" -> {
                category = "Архив"
                val archive = analyzeArchive(file)
                score += archive.first
                reasons.addAll(archive.second)
            }
            "plist", "txt", "cfg", "ini", "xml", "log", "md", "sh", "bat", "cmd", "ps1", "rbxlx", "rbxmx" -> {
                category = if (ext == "plist") "Plist" else "Текст"
                val bytes = readPrefix(file, 256 * 1024)
                if (bytes != null) {
                    val text = String(bytes, Charsets.UTF_8) + "\n" +
                        String(bytes, Charsets.ISO_8859_1) + "\n" +
                        String(bytes, Charsets.UTF_16BE)
                    val textScore = scoreText(text, TEXT_PATTERNS, category)
                    score += textScore.first
                    reasons.addAll(textScore.second)
                }
            }
            "rbxl", "rbxm" -> {
                category = "Roblox-модель"
                val bytes = readPrefix(file, 512 * 1024)
                if (bytes != null) {
                    val text = String(bytes, Charsets.ISO_8859_1).lowercase(Locale.ROOT)
                    val textScore = scoreText(text, TEXT_PATTERNS, "Модель")
                    score += textScore.first
                    reasons.addAll(textScore.second)
                }
            }
        }

        score = score.coerceIn(0, 100)
        if (score <= 0 || reasons.isEmpty()) return null
        if (isOrdinaryRobloxLauncher(file.name) && score < STRONG_SCORE) return null

        return FileMatch(
            path = file.absolutePath,
            score = score,
            category = category,
            reasons = reasons.toList()
        )
    }

    private fun isSelfArtifact(file: File): Boolean {
        val name = file.name.lowercase(Locale.ROOT)
        val path = file.absolutePath.lowercase(Locale.ROOT)
        val selfPackage = packageName.lowercase(Locale.ROOT)

        return path.contains(selfPackage) ||
            path.contains("robloxaudit") ||
            path.contains("tracedemo") ||
            path.contains("trace demo") ||
            name == "$selfPackage.apk" ||
            name == "robloxaudit.apk" ||
            name == "tracedemo.apk" ||
            name == "trace demo.apk" ||
            (name.startsWith("trace") && name.endsWith(".apk"))
    }

    private fun isOrdinaryRobloxLauncher(name: String): Boolean {
        val lower = name.lowercase(Locale.ROOT)
        return lower.contains("robloxplayer") ||
            lower.contains("robloxstudio") ||
            lower.contains("robloxcrashhandler") ||
            lower.contains("robloxlauncher")
    }

    private fun scoreName(name: String): Pair<Int, List<String>> {
        val lower = name.lowercase(Locale.ROOT)
        var score = 0
        val reasons = linkedSetOf<String>()

        for ((token, weight) in NAME_WEIGHTS) {
            if (lower.contains(token)) {
                score += weight
                reasons.add("Имя: $token")
            }
        }

        return Pair(score.coerceIn(0, 100), reasons.toList())
    }

    private fun analyzePackage(packageName: String, label: String): Pair<Int, List<String>> {
        if (packageName == ORIGINAL_ROBLOX_PACKAGE) {
            return Pair(0, emptyList())
        }

        val lowerPackage = packageName.lowercase(Locale.ROOT)
        val lowerLabel = label.lowercase(Locale.ROOT)
        val combined = "$lowerPackage $lowerLabel"
        var score = 0
        val reasons = linkedSetOf<String>()
        val seen = HashSet<String>()

        for ((token, weight) in PACKAGE_WEIGHTS) {
            if (combined.contains(token) && seen.add(token)) {
                score += weight
                reasons.add("Пакет/название: $token")
            }
        }

        if (packageName != ORIGINAL_ROBLOX_PACKAGE &&
            (lowerLabel.contains("roblox") || lowerPackage.contains("roblox"))
        ) {
            score += 60
            reasons.add("Roblox-клон: пакет не $ORIGINAL_ROBLOX_PACKAGE")
        }

        return Pair(score.coerceIn(0, 100), reasons.toList())
    }

    private fun scoreText(
        text: String,
        weights: Map<String, Int>,
        label: String
    ): Pair<Int, List<String>> {
        val lower = text.lowercase(Locale.ROOT)
        var score = 0
        val reasons = linkedSetOf<String>()

        for ((token, weight) in weights) {
            if (lower.contains(token)) {
                score += weight
                reasons.add("$label: $token")
            }
        }

        return Pair(score, reasons.toList())
    }

    private fun scoreJson(text: String): Pair<Int, List<String>> {
        val keys = linkedSetOf<String>()
        val values = linkedSetOf<String>()
        try {
            val parsed = JSONTokener(text).nextValue()
            collectJsonParts(parsed, keys, values, 0)
        } catch (e: Exception) {
            return scoreText(text, TEXT_PATTERNS, "JSON")
        }
        val combined = (keys + values).joinToString(" ")
        return scoreText(combined, TEXT_PATTERNS, "JSON")
    }

    private fun collectJsonParts(
        value: Any?,
        keys: MutableSet<String>,
        values: MutableSet<String>,
        depth: Int
    ) {
        if (value == null || depth > 8 || keys.size >= 2000 || values.size >= 4000) return

        when (value) {
            is JSONObject -> {
                val iterator = value.keys()
                while (iterator.hasNext() && keys.size < 2000) {
                    val key = iterator.next()
                    keys.add(key.lowercase(Locale.ROOT))
                    collectJsonParts(value.opt(key), keys, values, depth + 1)
                }
            }
            is JSONArray -> {
                val limit = minOf(value.length(), 1000)
                for (i in 0 until limit) {
                    collectJsonParts(value.opt(i), keys, values, depth + 1)
                }
            }
            is String -> {
                if (values.size < 4000) {
                    values.add(value.lowercase(Locale.ROOT).take(512))
                }
            }
            is Number, is Boolean -> {
                if (values.size < 4000) {
                    values.add(value.toString().lowercase(Locale.ROOT))
                }
            }
        }
    }

    private fun analyzeArchive(file: File): Pair<Int, List<String>> {
        var score = 0
        val reasons = linkedSetOf<String>()
        try {
            ZipFile(file).use { zip ->
                val names = ArrayList<String>()
                val list = zip.entries()
                while (list.hasMoreElements() && names.size < 4000) {
                    names.add(list.nextElement().name)
                }
                if (names.isEmpty()) return Pair(0, emptyList())
                reasons.add("Архив: ${names.size} записей")

                var luaCount = 0
                val dylibs = ArrayList<String>()
                var plistName: String? = null
                for (name in names) {
                    val lower = name.lowercase(Locale.ROOT)
                    if (lower.endsWith(".lua") || lower.endsWith(".luau")) luaCount++
                    if (lower.endsWith(".dylib") && !isSystemDylib(lower) && dylibs.size < 4) {
                        dylibs.add(lower.substringAfterLast('/'))
                    }
                    if (lower.startsWith("payload/") && lower.endsWith(".app/info.plist")) {
                        plistName = name
                    }
                }

                val joined = names
                    .filter { !it.lowercase(Locale.ROOT).contains("libswift") }
                    .joinToString("\n")
                val nameScore = scoreText(joined, TEXT_PATTERNS, "Архив")
                score += nameScore.first.coerceAtMost(60)
                reasons.addAll(nameScore.second.take(6))

                if (plistName != null) {
                    val plist = readZipEntry(zip, plistName, 256 * 1024)
                    if (plist != null) {
                        val plistText = String(plist, Charsets.ISO_8859_1) + "\n" +
                            String(plist, Charsets.UTF_16BE) + "\n" +
                            String(plist, Charsets.UTF_16LE)
                        val infoScore = scoreText(plistText, TEXT_PATTERNS, "Info.plist")
                        score += infoScore.first.coerceAtMost(40)
                        reasons.addAll(infoScore.second.take(5))
                        if (plistText.lowercase(Locale.ROOT).contains("com.roblox")) {
                            score += 10
                            reasons.add("Info.plist: com.roblox")
                        }
                    }
                }

                if (dylibs.isNotEmpty()) {
                    score += 20
                    reasons.add("Встроенные dylib: ${dylibs.joinToString(", ")}")
                }
                if (luaCount > 0) {
                    score += if (luaCount >= 3) 25 else 15
                    reasons.add("Архив: Lua-скриптов $luaCount")
                }

                var scannedLua = 0
                for (name in names) {
                    if (scannedLua >= 3) break
                    val lower = name.lowercase(Locale.ROOT)
                    if (!lower.endsWith(".lua") && !lower.endsWith(".luau")) continue
                    val bytes = readZipEntry(zip, name, 128 * 1024) ?: continue
                    scannedLua++
                    val textScore = scoreText(String(bytes, Charsets.UTF_8), TEXT_PATTERNS, "Lua в архиве")
                    score += (textScore.first / 2).coerceAtMost(30)
                    reasons.addAll(textScore.second.take(3))
                }

                val joinedLower = joined.lowercase(Locale.ROOT)
                if (joinedLower.contains("embedded.mobileprovision")) {
                    reasons.add("Архив: sideload-приложение")
                }
                if (joinedLower.contains("androidmanifest.xml")) {
                    reasons.add("Архив: APK-пакет")
                }
            }
        } catch (e: Exception) {
            return Pair(score.coerceIn(0, 100), reasons.toList())
        }
        return Pair(score.coerceIn(0, 100), reasons.toList())
    }

    private fun isSystemDylib(lower: String): Boolean {
        val base = lower.substringAfterLast('/')
        return base.startsWith("libswift") || base.startsWith("libobjc") || base.startsWith("libc++") ||
            base.startsWith("libsystem") || base.startsWith("libxpc")
    }

    private fun readZipEntry(zip: ZipFile, name: String, maxBytes: Int): ByteArray? {
        return try {
            val entry = zip.getEntry(name) ?: return null
            zip.getInputStream(entry).use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(16 * 1024)
                var total = 0
                while (total < maxBytes) {
                    val read = input.read(buffer, 0, minOf(buffer.size, maxBytes - total))
                    if (read <= 0) break
                    out.write(buffer, 0, read)
                    total += read
                }
                out.toByteArray()
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun analyzePe(file: File): PeAnalysis {
        val data = readPrefix(file, 8 * 1024 * 1024) ?: return PeAnalysis(0, emptyList())
        if (data.size < 64) return PeAnalysis(0, emptyList())
        if (u8(data, 0) != 0x4D || u8(data, 1) != 0x5A) {
            return PeAnalysis(0, emptyList())
        }

        val peOffsetLong = u32(data, 0x3C)
        if (peOffsetLong < 0x40L || peOffsetLong + 24L > data.size.toLong()) {
            return PeAnalysis(0, emptyList())
        }
        val peOffset = peOffsetLong.toInt()
        if (u32(data, peOffset) != 0x00004550L) {
            return PeAnalysis(0, emptyList())
        }

        val sectionsCount = u16(data, peOffset + 6)
        val optionalSize = u16(data, peOffset + 20)
        val optionalStart = peOffset + 24
        if (optionalSize < 96 || optionalStart + optionalSize > data.size) {
            return PeAnalysis(0, emptyList())
        }

        val magic = u16(data, optionalStart)
        val is64 = magic == 0x20B
        if (magic != 0x10B && magic != 0x20B) {
            return PeAnalysis(0, emptyList())
        }

        val dataDirStart = optionalStart + if (is64) 112 else 96
        if (dataDirStart + 16 > data.size) {
            return PeAnalysis(0, emptyList())
        }
        val importRva = u32(data, dataDirStart + 8)
        val importSize = u32(data, dataDirStart + 12)

        val sections = mutableListOf<PeSection>()
        val sectionTable = optionalStart + optionalSize
        for (i in 0 until minOf(sectionsCount, 96)) {
            val off = sectionTable + i * 40
            if (off + 40 > data.size) break
            sections.add(
                PeSection(
                    name = readCString(data, off, 8),
                    virtualAddress = u32(data, off + 12),
                    virtualSize = u32(data, off + 8),
                    rawSize = u32(data, off + 16),
                    rawPointer = u32(data, off + 20)
                )
            )
        }
        if (sections.isEmpty()) return PeAnalysis(0, emptyList())

        val dlls = linkedSetOf<String>()
        val imports = linkedSetOf<String>()

        if (importRva != 0L && importSize != 0L) {
            var descOff = rvaToOffset(importRva, sections, data.size)
            var descriptorCount = 0

            while (descOff >= 0 && descOff + 20 <= data.size && descriptorCount < 128) {
                val originalFirstThunk = u32(data, descOff)
                val nameRva = u32(data, descOff + 12)
                val firstThunk = u32(data, descOff + 16)
                if (originalFirstThunk == 0L && nameRva == 0L && firstThunk == 0L) break

                val dllOff = rvaToOffset(nameRva, sections, data.size)
                if (dllOff >= 0) {
                    val dll = readCString(data, dllOff, 128).lowercase(Locale.ROOT)
                    if (dll.isNotEmpty()) dlls.add(dll)
                }

                val thunkRva = if (originalFirstThunk != 0L) originalFirstThunk else firstThunk
                val thunkOff = rvaToOffset(thunkRva, sections, data.size)
                if (thunkOff >= 0) {
                    val step = if (is64) 8 else 4
                    var t = 0
                    while (t < 256 && imports.size < 4096) {
                        val entryOff = thunkOff + t * step
                        if (entryOff + step > data.size) break
                        val value = if (is64) u64(data, entryOff) else u32(data, entryOff)
                        if (value == 0L) break

                        val isOrdinal = if (is64) {
                            (value and Long.MIN_VALUE) != 0L
                        } else {
                            (value and 0x80000000L) != 0L
                        }

                        if (!isOrdinal) {
                            val nameOff = rvaToOffset(value and 0x7FFFFFFFL, sections, data.size)
                            if (nameOff >= 0) {
                                val functionName = readCString(data, nameOff + 2, 128)
                                if (functionName.isNotEmpty()) {
                                    imports.add(functionName.lowercase(Locale.ROOT))
                                }
                            }
                        }
                        t++
                    }
                }

                descOff += 20
                descriptorCount++
            }
        }

        var score = 0
        val reasons = linkedSetOf<String>()

        if (dlls.any { it.contains("lua") || it.contains("luau") }) {
            score += 14
            reasons.add("PE: DLL Lua/Luau")
        }

        for (api in imports) {
            val weight = IMPORT_WEIGHTS[api] ?: 0
            if (weight > 0) {
                score += weight
                reasons.add("PE: импорт $api")
            }
        }

        val patternLength = minOf(data.size, 4 * 1024 * 1024)
        val binaryText = String(data, 0, patternLength, Charsets.ISO_8859_1)
            .lowercase(Locale.ROOT)
        for ((token, weight) in BINARY_PATTERNS) {
            if (binaryText.contains(token)) {
                score += weight
                reasons.add("Бинарный паттерн: $token")
            }
        }

        return PeAnalysis(score.coerceIn(0, 100), reasons.toList())
    }

    private fun readPrefix(file: File, maxBytes: Int): ByteArray? {
        return try {
            val expected = minOf(file.length(), maxBytes.toLong()).toInt()
            if (expected <= 0) {
                null
            } else {
                val data = ByteArray(expected)
                var offset = 0
                file.inputStream().use { input ->
                    while (offset < expected) {
                        val read = input.read(data, offset, expected - offset)
                        if (read <= 0) break
                        offset += read
                    }
                }
                if (offset == expected) data else data.copyOf(offset)
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun rvaToOffset(rva: Long, sections: List<PeSection>, dataSize: Int): Int {
        val address = rva and 0x7FFFFFFFL
        for (section in sections) {
            val span = maxOf(section.virtualSize, section.rawSize)
            if (address >= section.virtualAddress && address < section.virtualAddress + span) {
                val offset = section.rawPointer + (address - section.virtualAddress)
                if (offset >= 0L && offset < dataSize.toLong()) return offset.toInt()
            }
        }
        return -1
    }

    private fun readCString(data: ByteArray, offset: Int, maxLen: Int): String {
        if (offset < 0 || offset >= data.size) return ""
        val sb = StringBuilder()
        val end = minOf(data.size, offset + maxLen)
        var i = offset
        while (i < end) {
            val b = data[i].toInt() and 0xFF
            if (b == 0) break
            if (b < 32 || b > 126) break
            sb.append(b.toChar())
            i++
        }
        return sb.toString()
    }

    private fun u8(data: ByteArray, offset: Int): Int {
        return if (offset >= 0 && offset < data.size) data[offset].toInt() and 0xFF else 0
    }

    private fun u16(data: ByteArray, offset: Int): Int {
        return u8(data, offset) or (u8(data, offset + 1) shl 8)
    }

    private fun u32(data: ByteArray, offset: Int): Long {
        return u16(data, offset).toLong() or (u16(data, offset + 2).toLong() shl 16)
    }

    private fun u64(data: ByteArray, offset: Int): Long {
        return u32(data, offset) or (u32(data, offset + 4) shl 32)
    }

    private fun formatReport(result: AuditResult): String {
        val files = result.fileMatches.filter {
            showWeakMatches || it.score >= STRONG_SCORE
        }
        val packages = result.packageMatches.filter {
            showWeakMatches || it.score >= STRONG_SCORE
        }
        val hidden = (result.fileMatches.size - files.size) +
            (result.packageMatches.size - packages.size)

        val sb = StringBuilder()

        sb.appendLine("=== TRACE 3.3.3 ===")
        sb.appendLine("Корень: ${result.rootPath}")
        sb.appendLine("Файлов проверено: ${result.filesScanned}")
        sb.appendLine("Папок проверено: ${result.dirsScanned}")
        sb.appendLine("Пропущено папок: ${result.skippedDirs}")
        sb.appendLine("Ошибок доступа: ${result.errors}")
        sb.appendLine("Показаны слабые совпадения: ${if (showWeakMatches) "да" else "нет"}")
        sb.appendLine()

        if (files.isEmpty() && packages.isEmpty()) {
            when {
                result.errors > 0 -> sb.appendLine(
                    "Статус: СОВПАДЕНИЙ НЕ НАЙДЕНО (есть ошибки доступа)"
                )
                hidden > 0 -> sb.appendLine(
                    "Статус: СИЛЬНЫХ СОВПАДЕНИЙ НЕ НАЙДЕНО (слабых скрыто: $hidden)"
                )
                else -> sb.appendLine("Статус: ЧИСТО")
            }
            if (hidden > 0) {
                sb.appendLine("Включи «Показать слабые совпадения», чтобы увидеть скрытые находки.")
            } else {
                sb.appendLine("Подозрительных файлов, папок и пакетов не найдено.")
            }
        } else {
            sb.appendLine("Статус: НАЙДЕНЫ СОВПАДЕНИЯ")
            sb.appendLine("Файлов/папок: ${files.size}")
            sb.appendLine("Пакетов: ${packages.size}")
            if (hidden > 0) sb.appendLine("Слабых скрыто: $hidden")
            sb.appendLine()

            if (files.isNotEmpty()) {
                sb.appendLine("--- ФАЙЛЫ И ПАПКИ ---")
                for (match in files) {
                    sb.appendLine("${match.path}  [${match.score}/100]  ${match.category}")
                    for (reason in match.reasons) {
                        sb.appendLine("  • $reason")
                    }
                }
                sb.appendLine()
            }

            if (packages.isNotEmpty()) {
                sb.appendLine("--- ПАКЕТЫ ---")
                for (match in packages) {
                    sb.appendLine("${match.packageName} | ${match.label} | ${match.score}/100")
                    for (reason in match.reasons) {
                        sb.appendLine("  • $reason")
                    }
                }
            }
        }

        return sb.toString().trimEnd()
    }

    private fun copyReport() {
        if (lastReport.isEmpty()) {
            Toast.makeText(this, "Отчёт ещё не готов", Toast.LENGTH_SHORT).show()
            return
        }

        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        clipboard.setPrimaryClip(ClipData.newPlainText("Roblox Audit Report", lastReport))
        Toast.makeText(this, "Отчёт скопирован", Toast.LENGTH_SHORT).show()
    }

    private fun onMenuItem(id: String) {
        closeSidebar()

        when (id) {
            "scan" -> Unit
            "results" -> {
                pageScroll.post {
                    pageScroll.smoothScrollTo(0, reportCardView.top)
                }
            }
            "about" -> showAboutDialog()
            else -> {
                val section = when (id) {
                    "search" -> "Поиск файлов"
                    "sha" -> "База SHA-256"
                    "everything" -> "Everything"
                    "history" -> "История"
                    "pult" -> "Пульт"
                    "diag" -> "Диагностика"
                    else -> id
                }
                Toast.makeText(
                    this,
                    "Раздел «$section» в этой сборке недоступен.",
                    Toast.LENGTH_SHORT
                ).show()
            }
        }
    }

    private fun showAboutDialog() {
        AlertDialog.Builder(this)
            .setTitle("О сканере")
            .setMessage(
                "Trace 3.3.3 — локальная read-only проверка.\n\n" +
                    "Анализирует PE-заголовки и импорты EXE/DLL, бинарные паттерны, скрипты Lua/Luau и JSON-конфигурации, проверяет установленные пакеты и ищет Roblox-клоны. Каждой находке даёт оценку от 0 до 100. Не изменяет файлы, не использует root и не выходит в сеть.\n\n" +
                    "Отчёт можно скопировать кнопкой в разделе «Отчёт»."
            )
            .setPositiveButton("Понятно", null)
            .show()
    }

    private inner class ContourView(context: Context) : View(context) {

        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)

            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return

            paint.color = Color.parseColor("#5F8C70")
            paint.alpha = 70
            paint.strokeWidth = dpF(0.8f)

            for (i in 0..8) {
                val y = h * (0.2f + i * 0.08f)
                val path = Path()
                path.moveTo(0f, y)
                for (x in 0..20) {
                    val px = w * x / 20f
                    val py = y + sin(x * 0.55f + i * 0.4f) * h * 0.025f
                    path.lineTo(px, py)
                }
                canvas.drawPath(path, paint)
            }

            paint.alpha = 120
            paint.strokeWidth = dpF(0.9f)

            for (i in 0..7) {
                val path = Path()
                val cx = w * 0.55f
                val cy = h * 0.5f
                val rx = w * (0.10f + i * 0.055f)
                val ry = h * (0.07f + i * 0.05f)
                path.addOval(cx - rx, cy - ry, cx + rx, cy + ry, Path.Direction.CW)
                canvas.drawPath(path, paint)
            }

            paint.color = ACCENT
            paint.alpha = 220
            paint.strokeWidth = dpF(1.4f)

            val path = Path()
            path.moveTo(w * 0.15f, h * 0.85f)
            path.cubicTo(
                w * 0.35f,
                h * 0.35f,
                w * 0.55f,
                h * 0.75f,
                w * 0.85f,
                h * 0.25f
            )
            canvas.drawPath(path, paint)
        }
    }

    private data class TabViews(
        val container: LinearLayout,
        val icon: TextView,
        val label: TextView
    )

    private data class FileMatch(
        val path: String,
        val score: Int,
        val category: String,
        val reasons: List<String>
    )

    private data class PackageMatch(
        val packageName: String,
        val label: String,
        val score: Int,
        val reasons: List<String>
    )

    private data class PeSection(
        val name: String,
        val virtualAddress: Long,
        val virtualSize: Long,
        val rawSize: Long,
        val rawPointer: Long
    )

    private data class PeAnalysis(
        val score: Int,
        val reasons: List<String>
    )

    private data class AuditResult(
        val rootPath: String,
        val filesScanned: Long,
        val dirsScanned: Long,
        val skippedDirs: Long,
        val errors: Long,
        val elapsedMs: Long,
        val fileMatches: List<FileMatch>,
        val packageMatches: List<PackageMatch>
    )

    companion object {
        private const val MATCH_PARENT = ViewGroup.LayoutParams.MATCH_PARENT
        private const val WRAP_CONTENT = ViewGroup.LayoutParams.WRAP_CONTENT
        private const val REQUEST_READ_STORAGE = 1001
        private const val ORIGINAL_ROBLOX_PACKAGE = "com.roblox.client"
        private const val STRONG_SCORE = 50

        private val NAME_WEIGHTS = linkedMapOf(
            "delta" to 18,
            "arceus" to 20,
            "codex" to 20,
            "hydrogen" to 20,
            "fluxus" to 22,
            "krnl" to 22,
            "vegax" to 20,
            "trigon" to 20,
            "evon" to 20,
            "script" to 8,
            ".lua" to 3,
            ".luau" to 3,
            ".apk" to 2,
            "autoexec" to 24,
            "workspace" to 8,
            "xeno" to 22,
            "solara" to 22,
            "wave" to 10,
            "swift" to 10,
            "matcha" to 22,
            "summit x" to 24,
            "summit" to 12,
            "jjsploit" to 24,
            "synapse" to 22,
            "executor" to 24,
            "injector" to 20,
            "exploit" to 14,
            "cheat" to 10,
            "script-ware" to 22,
            "scriptware" to 22,
            "cryptic" to 20,
            "opiumware" to 20,
            "evelyn" to 16,
            "speed hack" to 16,
            "key system" to 16,
            ".ipa" to 4,
            ".dylib" to 8,
            "mod menu" to 20,
            "infinite yield" to 20,
            "rayfield" to 14
        )

        private val PACKAGE_WEIGHTS = linkedMapOf(
            "delta" to 16,
            "arceus" to 22,
            "codex" to 22,
            "hydrogen" to 22,
            "fluxus" to 22,
            "krnl" to 22,
            "vegax" to 22,
            "trigon" to 22,
            "evon" to 22,
            "xeno" to 22,
            "solara" to 22,
            "wave" to 12,
            "swift" to 12,
            "matcha" to 22,
            "summit x" to 24,
            "summit" to 12,
            "jjsploit" to 22,
            "synapse" to 22,
            "executor" to 28,
            "injector" to 24,
            "exploit" to 20,
            "cheat" to 14,
            "autoexec" to 26,
            "script" to 8,
            "workspace" to 6,
            "mod" to 6,
            "modded" to 12
        )

        private val TEXT_PATTERNS = linkedMapOf(
            "autoexec" to 24,
            "executor" to 22,
            "injector" to 20,
            "inject" to 14,
            "loadstring" to 16,
            "getgenv" to 24,
            "getrenv" to 20,
            "hookfunction" to 24,
            "hookmetamethod" to 24,
            "getrawmetatable" to 22,
            "setreadonly" to 20,
            "checkcaller" to 20,
            "iscclosure" to 18,
            "newcclosure" to 18,
            "getconnections" to 20,
            "queue_on_teleport" to 20,
            "firetouchinterest" to 14,
            "decompile" to 20,
            "setclipboard" to 8,
            "game:httpget" to 14,
            "game:httppost" to 14,
            "request(" to 10,
            "httpservice" to 6,
            "discord.com/api/webhooks" to 24,
            "webhook" to 16,
            "workspace" to 4,
            "script" to 4,
            "require(" to 4,
            "rbxassetid" to 3,
            "xeno" to 14,
            "solara" to 14,
            "wave" to 8,
            "swift" to 8,
            "delta" to 10,
            "matcha" to 14,
            "summit x" to 16,
            "summit" to 8,
            "fluxus" to 14,
            "jjsploit" to 16,
            "krnl" to 14,
            "synapse" to 16,
            "arceus" to 12,
            "codex" to 12,
            "hydrogen" to 12,
            "vegax" to 12,
            "trigon" to 12,
            "evon" to 12,
            "speed hack" to 16,
            "walkspeed" to 12,
            "jumppower" to 12,
            "infinite jump" to 12,
            "fly hack" to 12,
            "noclip" to 10,
            "god mode" to 12,
            "aimbot" to 12,
            "script_key" to 14,
            "scriptkey" to 12,
            "key system" to 12,
            "keysystem" to 12,
            "hwid" to 10,
            "getgc" to 10,
            "getinstances" to 10,
            "getnilinstances" to 10,
            "getloadedmodules" to 10,
            "getactors" to 10,
            "getcustomasset" to 12,
            "secure_call" to 10,
            "getscriptclosure" to 10,
            "getscriptbytecode" to 12,
            "lz4compress" to 10,
            "lz4decompress" to 10,
            "firesignal" to 10,
            "fireclickdetector" to 10,
            "setrawmetatable" to 12,
            "isreadonly" to 10,
            "make_writeable" to 12,
            "getnamecallmethod" to 10,
            "setnamecallmethod" to 12,
            "getsenv" to 12,
            "iscclosure" to 10,
            "newcclosure" to 10,
            "syn.request" to 8,
            "webhook" to 14,
            "discord.com/api/webhooks" to 20,
            "script-ware" to 14,
            "scriptware" to 14,
            "cryptic" to 12,
            "opiumware" to 12,
            "evelyn" to 10,
            "rayfield" to 12,
            "infinite yield" to 16,
            "owlhub" to 14
        )

        private val BINARY_PATTERNS = linkedMapOf(
            "executor" to 20,
            "injector" to 20,
            "getgenv" to 24,
            "hookfunction" to 24,
            "hookmetamethod" to 24,
            "loadstring" to 14,
            "autoexec" to 24,
            "xeno" to 14,
            "solara" to 14,
            "fluxus" to 14,
            "krnl" to 14,
            "synapse" to 14,
            "jjsploit" to 14,
            "matcha" to 14,
            "summit x" to 14,
            "summit" to 8,
            "wave executor" to 18,
            "swift executor" to 18,
            "delta executor" to 18,
            "delta" to 10,
            "wave" to 8,
            "swift" to 8,
            "arceus" to 12,
            "codex" to 12,
            "hydrogen" to 12,
            "vegax" to 12,
            "trigon" to 12,
            "evon" to 12,
            "script hub" to 12,
            "scripthub" to 12,
            "mobilesubstrate" to 12,
            "substrate" to 10,
            "cydia" to 8,
            "frida" to 10,
            "dobby" to 10,
            "ellekit" to 8,
            "libhooker" to 8,
            "getrawmetatable" to 16,
            "setreadonly" to 12,
            "firetouchinterest" to 12,
            "queue_on_teleport" to 12
        )

        private val IMPORT_WEIGHTS = linkedMapOf(
            "writeprocessmemory" to 20,
            "readprocessmemory" to 12,
            "virtualallocex" to 16,
            "createremotethread" to 20,
            "openprocess" to 6,
            "ntreadvirtualmemory" to 12,
            "ntwritevirtualmemory" to 20,
            "ntcreatethreadex" to 18,
            "ntallocatevirtualmemory" to 10,
            "queueuserapc" to 16,
            "setwindowshookexa" to 14,
            "setwindowshookexw" to 14,
            "ldrloaddll" to 12,
            "rtlcreateuserthread" to 16,
            "createtoolhelp32snapshot" to 8,
            "process32firstw" to 5,
            "process32nextw" to 5,
            "isdebuggerpresent" to 4,
            "checkremotedebuggerpresent" to 8,
            "ntqueryinformationprocess" to 10,
            "getasynckeystate" to 8,
            "setclipboarddata" to 6,
            "lual_loadbuffer" to 20,
            "lual_loadbufferx" to 20,
            "lual_newstate" to 14,
            "lua_pcall" to 10,
            "lual_openlibs" to 10,
            "lua_newstate" to 12,
            "lual_loadstring" to 18,
            "lual_loadfile" to 12
        )
    }
}
