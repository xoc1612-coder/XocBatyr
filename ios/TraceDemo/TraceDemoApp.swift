import SwiftUI
import UIKit
import Foundation
import Dispatch

@main
struct TraceDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

private let colorBg = Color(hex: 0x0B1411)
private let colorSidebarBg = Color(hex: 0x09110E)
private let colorContentBg = Color(hex: 0x0E1814)
private let colorCard = Color(hex: 0x13211B)
private let colorCardDeep = Color(hex: 0x0B1410)
private let colorCardAlt = Color(hex: 0x182C22)
private let colorBorder = Color(hex: 0x243A30)
private let colorText = Color(hex: 0xE7F2EC)
private let colorMuted = Color(hex: 0x8AA196)
private let colorAccent = Color(hex: 0xB7E3A6)
private let colorAccentDark = Color(hex: 0x0B1511)
private let colorOk = Color(hex: 0x8FD48A)
private let colorWarn = Color(hex: 0xE0A35A)
private let colorDanger = Color(hex: 0xE06B6B)

private struct Finding: Identifiable {
    let id = UUID()
    let path: String
    let label: String?
    let score: Int
    let category: String
    let weak: Bool
    let isPackage: Bool
    let reasons: [String]
}

private let sampleFindings: [Finding] = [
    Finding(
        path: "Download/Delta/DeltaExecutor.exe",
        label: nil,
        score: 92,
        category: "Delta",
        weak: false,
        isPackage: false,
        reasons: [
            "Имя: Delta",
            "PE32+, секций: 6, импортов: 84",
            "API-импорты: WriteProcessMemory, CreateRemoteThread, VirtualAllocEx",
            "Бинарный паттерн: Delta",
            "Содержимое: executor"
        ]
    ),
    Finding(
        path: "Download/workspace/autoexec.lua",
        label: nil,
        score: 84,
        category: "Lua",
        weak: false,
        isPackage: false,
        reasons: [
            "Имя: workspace",
            "Имя: autoexec",
            "Имя: .lua",
            "Lua: getgenv",
            "Lua: hookfunction",
            "Lua: loadstring"
        ]
    ),
    Finding(
        path: "com.roblox.client.mod",
        label: "Roblox Mod",
        score: 86,
        category: "Roblox-клон",
        weak: false,
        isPackage: true,
        reasons: [
            "Пакет/название: mod",
            "Roblox-клон: пакет не com.roblox.client"
        ]
    ),
    Finding(
        path: "Download/tools/workspace",
        label: nil,
        score: 30,
        category: "Папка",
        weak: true,
        isPackage: false,
        reasons: ["Имя: workspace"]
    ),
    Finding(
        path: "Download/wave-notes.txt",
        label: nil,
        score: 28,
        category: "Файл",
        weak: true,
        isPackage: false,
        reasons: ["Имя: wave"]
    ),
    Finding(
        path: "Download/random.apk",
        label: nil,
        score: 22,
        category: "Файл",
        weak: true,
        isPackage: false,
        reasons: ["Имя: .apk"]
    )
]

private enum HeroState: Equatable {
    case ready
    case scanning
    case clean
    case found
    case error

    var badge: String {
        switch self {
        case .ready: return "● ОЖИДАНИЕ"
        case .scanning: return "● ПРОВЕРКА"
        case .clean: return "● ГОТОВО"
        case .found: return "● НАЙДЕНО"
        case .error: return "● ОШИБКА"
        }
    }

    var title: String {
        switch self {
        case .ready: return "Готов к проверке"
        case .scanning: return "Идёт проверка"
        case .clean: return "Чисто"
        case .found: return "Найдены совпадения"
        case .error: return "Есть ошибки доступа"
        }
    }

    var description: String {
        switch self {
        case .ready:
            return "Демо-проверка: имитация поиска файлов и приложений."
        case .scanning:
            return "Сканирую демо-набор файлов и приложений…"
        case .clean:
            return "Совпадений не найдено. Результат доступен во вкладке «Отчёт»."
        case .found:
            return "Открой вкладку «Отчёт»: оценки достоверности и признаки."
        case .error:
            return "Совпадений нет, но часть папок недоступна."
        }
    }

    var buttonTitle: String {
        switch self {
        case .scanning: return "Идёт проверка…"
        default: return "Начать проверку"
        }
    }

    var color: Color {
        switch self {
        case .ready, .scanning:
            return colorAccent
        case .clean:
            return colorOk
        case .found:
            return colorDanger
        case .error:
            return colorWarn
        }
    }
}

private enum AppTab: Hashable {
    case scan
    case report
    case about
}

struct ContentView: View {
    @State private var tab: AppTab = .scan
    @State private var heroState: HeroState = .ready
    @State private var progress: Double = 0
    @State private var filesScanned = 0
    @State private var elapsed = 0.0
    @State private var speed = 0
    @State private var showWeak = false
    @State private var copied = false
    @State private var toast: String?
    @State private var scanTask: Task<Void, Never>?
    @State private var isPaused = false
    @State private var currentPath = "Ожидание запуска"
    @State private var includeDeleted = false
    @State private var useCache = false
    @State private var browserHistory = false
    @State private var windowsArtifacts = false
    @State private var allExtensions = false

    var body: some View {
        ZStack(alignment: .bottom) {
            colorBg.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                currentScreen
                bottomBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let toast {
                Text(toast)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(colorText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(colorCardAlt)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(colorBorder, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 86)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Navigation

    private var topBar: some View {
        HStack(spacing: 10) {
            logo(size: 32, fontSize: 15)
            VStack(alignment: .leading, spacing: 2) {
                Text("TRACE")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(colorText)
                    .tracking(1)
                Text("ROBLOX SCANNER")
                    .font(.system(size: 6, weight: .semibold))
                    .foregroundColor(colorMuted)
                    .tracking(1.8)
            }

            Spacer()

            Text("ДЕМО")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(colorAccent)
                .tracking(0.8)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(colorCardAlt)
                .overlay(
                    Capsule().stroke(Color(hex: 0x7FC77A).opacity(0.55), lineWidth: 1)
                )
                .clipShape(Capsule())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(colorSidebarBg.ignoresSafeArea(edges: .top))
        .overlay(
            Rectangle()
                .fill(Color(hex: 0x17271F))
                .frame(height: 1),
            alignment: .bottom
        )
    }

    @ViewBuilder
    private var currentScreen: some View {
        switch tab {
        case .scan:
            scanScreen
        case .report:
            reportScreen
        case .about:
            aboutScreen
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tabButton(.scan, icon: "viewfinder", title: "Сканер", badge: nil)
            tabButton(
                .report,
                icon: "doc.text",
                title: "Отчёт",
                badge: heroState == .found ? "\(visibleFindings.count)" : nil
            )
            tabButton(.about, icon: "info.circle", title: "О сканере", badge: nil)
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(colorSidebarBg.ignoresSafeArea(edges: .bottom))
        .overlay(
            Rectangle()
                .fill(Color(hex: 0x17271F))
                .frame(height: 1),
            alignment: .top
        )
    }

    private func tabButton(
        _ target: AppTab,
        icon: String,
        title: String,
        badge: String?
    ) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                tab = target
            }
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: 28, height: 24)

                    if let badge {
                        Text(badge)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(colorAccentDark)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(colorAccent)
                            .clipShape(Circle())
                            .offset(x: 12, y: -5)
                    }
                }

                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(tab == target ? colorAccent : colorMuted)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: - Scanner screen

    private var scanScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                screenHeader(
                    title: "Сканирование",
                    subtitle: "Демо-проверка следов читов Roblox на этом iPhone.",
                    date: dateLabel
                )

                heroCard
                statsCard

                sectionTitle("Область проверки")
                scopeList

                extraTogglesRow

                weakToggleRow

                sectionTitle("Последняя проверка")
                lastCheckCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(heroState.badge)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(heroState.color)
                        .tracking(0.6)

                    Text(heroState.title)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(colorText)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(heroState.description)
                        .font(.system(size: 13))
                        .foregroundColor(colorMuted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 2)

                TopographyView()
                    .frame(width: 88, height: 120)
            }

            if heroState == .scanning {
                HStack(spacing: 8) {
                    Button(action: togglePause) {
                        HStack(spacing: 6) {
                            Image(systemName: isPaused ? "play.fill" : "pause.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text(isPaused ? "Продолжить" : "Пауза")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundColor(colorText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(colorCardAlt)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(colorBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PressableButtonStyle())

                    Button(action: stopScan) {
                        HStack(spacing: 6) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("Остановить")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundColor(colorAccentDark)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(colorAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            } else {
                Button(action: startScan) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(heroState.buttonTitle)
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundColor(colorAccentDark)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(colorAccent)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [colorCard, colorCardAlt],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                statColumn("Проверено", "\(filesScanned)")
                statColumn(
                    "Совпадения",
                    "\(heroState == .found ? visibleFindings.count : 0)"
                )
                statColumn("Скорость", "\(speed) ф/с")
                statColumn("Время", formatDuration(elapsed))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(colorBorder)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0x6FA77B), colorAccent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, min(geo.size.width, geo.size.width * progress)))
                        .shadow(color: colorAccent.opacity(0.55), radius: 6)
                }
            }
            .frame(height: 5)
            .opacity(heroState == .scanning ? 1 : 0)

            Text(statusLine)
                .font(.system(size: 11))
                .foregroundColor(colorMuted)

            Text(currentPath)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundColor(colorMuted)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(14)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func statColumn(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundColor(colorMuted)
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(colorText)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scopeList: some View {
        VStack(spacing: 8) {
            scopeRow(
                icon: "bolt.fill",
                title: "Быстрая",
                subtitle: "Загрузки, рабочий стол, Temp и Roblox",
                selected: true
            )
            scopeRow(
                icon: "desktopcomputer",
                title: "Весь компьютер",
                subtitle: "Все локальные фиксированные диски",
                selected: false
            )
            scopeRow(
                icon: "folder",
                title: "Своя папка",
                subtitle: "Выбранный каталог и его подпапки",
                selected: false
            )
            scopeRow(
                icon: "doc",
                title: "Один файл",
                subtitle: "Выбери файл и проверь только его",
                selected: false
            )
        }
    }

    private var extraTogglesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                toggleChip("Удалённые файлы", isOn: $includeDeleted)
                toggleChip("Использовать кеш", isOn: $useCache)
                toggleChip("История браузеров", isOn: $browserHistory)
                toggleChip("Windows", isOn: $windowsArtifacts)
                toggleChip("Все расширения", isOn: $allExtensions)
            }
            .padding(.vertical, 2)
        }
    }

    private func toggleChip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(isOn.wrappedValue ? colorAccent : colorMuted)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isOn.wrappedValue ? colorText : colorMuted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 40)
            .background(colorCard)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(
                        isOn.wrappedValue ? Color(hex: 0x7FC77A) : colorBorder,
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title)
        .accessibilityValue(isOn.wrappedValue ? "Включено" : "Выключено")
    }

    private func scopeRow(
        icon: String,
        title: String,
        subtitle: String,
        selected: Bool
    ) -> some View {
        Button {
            if !selected {
                showToast("В этой демо-сборке доступна быстрая проверка.")
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(selected ? colorAccent : colorMuted)
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(colorText)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(colorMuted)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(selected ? colorAccent : colorMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .background(selected ? Color(hex: 0x1B3025) : colorCard)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selected ? Color(hex: 0x7FC77A) : colorBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(selected ? 1 : 0.78)
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var weakToggleRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Показать слабые совпадения")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(colorText)
                Text("Находки с низкой достоверностью")
                    .font(.system(size: 10))
                    .foregroundColor(colorMuted)
            }

            Spacer()

            Toggle("", isOn: $showWeak)
                .labelsHidden()
                .tint(colorAccent)
                .accessibilityLabel("Показать слабые совпадения")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var lastCheckCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "clock")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(colorMuted)
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(lastTitle)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(lastTitleColor)
                Text(lastSubtitle)
                    .font(.system(size: 11))
                    .foregroundColor(colorMuted)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            if heroState == .found {
                Button("Отчёт") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        tab = .report
                    }
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(colorAccent)
                .padding(.horizontal, 11)
                .frame(minHeight: 44)
                .background(Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(colorBorder, lineWidth: 1)
                )
                .buttonStyle(PressableButtonStyle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Report screen

    private var reportScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                screenHeader(
                    title: "Отчёт",
                    subtitle: "Находки текущего демо-сеанса.",
                    date: dateLabel
                )

                if heroState == .found {
                    reportSummary

                    weakToggleRow

                    HStack(alignment: .firstTextBaseline) {
                        Text("Находки")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(colorText)
                        Spacer()
                        Text("\(visibleFindings.count)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(colorAccent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(colorCardAlt)
                            .clipShape(Capsule())
                    }

                    if visibleFindings.isEmpty {
                        emptyState(
                            icon: "checkmark.shield",
                            title: "Совпадений нет",
                            message: "Включи слабые совпадения, чтобы увидеть находки с низкой достоверностью."
                        )
                    } else {
                        ForEach(visibleFindings) { finding in
                            findingCard(finding)
                        }
                    }

                    Button(action: copyReport) {
                        HStack(spacing: 8) {
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            Text(copied ? "Скопировано" : "Скопировать отчёт")
                        }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(colorAccentDark)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(colorAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .padding(.top, 2)
                } else if heroState == .scanning {
                    emptyState(
                        icon: "hourglass",
                        title: "Идёт проверка",
                        message: "Отчёт появится сразу после завершения сканирования."
                    )
                    Button("Показать сканер") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            tab = .scan
                        }
                    }
                    .buttonStyle(OutlineButtonStyle())
                } else {
                    emptyState(
                        icon: "doc.text",
                        title: "Отчёта пока нет",
                        message: "Запусти проверку на вкладке «Сканер», и результат появится здесь."
                    )
                    Button("Перейти к сканеру") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            tab = .scan
                        }
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
    }

    private var reportSummary: some View {
        HStack(spacing: 8) {
            summaryTile(value: "\(visibleFindings.count)", label: "Находок", tone: colorDanger)
            summaryTile(value: "742", label: "Файлов", tone: colorText)
            summaryTile(value: formatDuration(elapsed), label: "Время", tone: colorText)
        }
    }

    private func summaryTile(value: String, label: String, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(colorMuted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func findingCard(_ finding: Finding) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(finding.category)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(colorAccent)
                            .textCase(.uppercase)
                            .tracking(0.5)
                        if finding.weak {
                            Text("СЛАБОЕ")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(colorWarn)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(colorWarn.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }

                    Text(finding.path)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(colorText)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)

                    if finding.isPackage, let label = finding.label {
                        Text(label)
                            .font(.system(size: 11))
                            .foregroundColor(colorMuted)
                    }
                }

                Spacer(minLength: 4)

                Text("\(finding.score)")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(scoreColor(finding.score))
                    .frame(minWidth: 42, minHeight: 34)
                    .background(scoreColor(finding.score).opacity(0.13))
                    .clipShape(Capsule())
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(finding.reasons, id: \.self) { reason in
                    HStack(alignment: .top, spacing: 7) {
                        Text("•")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(colorMuted)
                        Text(reason)
                            .font(.system(size: 11))
                            .foregroundColor(colorMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func scoreColor(_ score: Int) -> Color {
        if score >= 80 { return colorDanger }
        if score >= 50 { return colorWarn }
        return colorMuted
    }

    // MARK: - About screen

    private var aboutScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                screenHeader(
                    title: "О сканере",
                    subtitle: "Trace 3.2.1 · iOS-демо.",
                    date: nil
                )

                infoCard(
                    icon: "viewfinder",
                    title: "Что это",
                    text: "Мобильный интерфейс TRACE для проверки следов читов Roblox. В демо доступны сканер, отчёт, оценки достоверности и слабые совпадения."
                )

                infoCard(
                    icon: "lock.shield",
                    title: "Ограничение iOS",
                    text: "iOS не даёт приложению читать чужие файлы и список установленных программ. Поэтому скан здесь имитируется; реальный обход памяти и пакетов работает в Android-сборке."
                )

                infoCard(
                    icon: "checklist",
                    title: "Что уже работает",
                    text: "Запуск, пауза и остановка проверки, прогресс, этапы, текущий путь, 4 области проверки, дополнительные переключатели, отчёт, слабые совпадения, карточки находок и копирование отчёта."
                )

                infoCard(
                    icon: "info.circle",
                    title: "Версия",
                    text: "TRACE 3.2.1 · демо-режим · один экран сканера, отдельные вкладки отчёта и информации."
                )
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
    }

    private func infoCard(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(colorAccent)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(colorText)
                Text(text)
                    .font(.system(size: 12))
                    .foregroundColor(colorMuted)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Helpers

    private func screenHeader(title: String, subtitle: String, date: String?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(colorText)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(colorMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            if let date {
                Text(date)
                    .font(.system(size: 10))
                    .foregroundColor(colorMuted)
                    .tracking(0.4)
                    .padding(.top, 4)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 18, weight: .bold))
            .foregroundColor(colorText)
            .padding(.top, 2)
    }

    private func emptyState(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(colorMuted)
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(colorText)
            Text(message)
                .font(.system(size: 12))
                .foregroundColor(colorMuted)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func logo(size: CGFloat, fontSize: CGFloat) -> some View {
        Text("//")
            .font(.system(size: fontSize, weight: .bold))
            .foregroundColor(colorAccentDark)
            .frame(width: size, height: size)
            .background(colorAccent)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var dateLabel: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "dd MMM · HH:mm"
        return formatter.string(from: Date()).uppercased()
    }

    private var allFindings: [Finding] {
        var result = sampleFindings

        if includeDeleted {
            result.append(
                Finding(
                    path: "Trash/Deleted/delta_old.lua",
                    label: nil,
                    score: 58,
                    category: "Удалённые",
                    weak: false,
                    isPackage: false,
                    reasons: [
                        "Корзина: .Trash",
                        "Имя: delta",
                        "Имя: .lua"
                    ]
                )
            )
        }

        if useCache {
            result.append(
                Finding(
                    path: "Cache/workspace_entry.json",
                    label: nil,
                    score: 54,
                    category: "Кэш",
                    weak: false,
                    isPackage: false,
                    reasons: [
                        "Кэш: workspace",
                        "JSON: autoexec"
                    ]
                )
            )
        }

        if browserHistory {
            result.append(
                Finding(
                    path: "Chrome/History · roblox delta executor",
                    label: nil,
                    score: 52,
                    category: "Браузеры",
                    weak: false,
                    isPackage: false,
                    reasons: [
                        "История браузера: delta",
                        "Демо-запись"
                    ]
                )
            )
        }

        if windowsArtifacts {
            result.append(
                Finding(
                    path: "Windows/UsrClass.dat",
                    label: nil,
                    score: 56,
                    category: "Windows",
                    weak: false,
                    isPackage: false,
                    reasons: [
                        "Windows-артефакт",
                        "Путь: ShellBags"
                    ]
                )
            )
        }

        if allExtensions {
            result.append(
                Finding(
                    path: "Download/tools/config.dat",
                    label: nil,
                    score: 50,
                    category: "Все расширения",
                    weak: false,
                    isPackage: false,
                    reasons: [
                        "Содержимое: executor",
                        "Расширение: .dat"
                    ]
                )
            )
        }

        return result
    }

    private var visibleFindings: [Finding] {
        allFindings.filter { showWeak || !$0.weak }
    }

    private var hiddenWeakCount: Int {
        showWeak ? 0 : allFindings.filter { $0.weak }.count
    }

    private var statusLine: String {
        switch heroState {
        case .ready:
            return "Ожидание запуска"
        case .scanning:
            if isPaused { return "Пауза" }
            return "\(stageFor(progress)) · \(Int(progress))% · \(filesScanned) файлов"
        case .clean:
            return "Завершено: чисто"
        case .found:
            return "Завершено: найдены совпадения"
        case .error:
            return "Завершено: ошибки доступа"
        }
    }

    private var lastTitle: String {
        switch heroState {
        case .ready:
            return "Проверок пока нет"
        case .scanning:
            return "Идёт проверка"
        case .clean:
            return "Чисто"
        case .found:
            return "Найдено: \(visibleFindings.count)"
        case .error:
            return "Ошибки доступа"
        }
    }

    private var lastTitleColor: Color {
        switch heroState {
        case .found:
            return visibleFindings.isEmpty ? colorOk : colorDanger
        case .clean:
            return colorOk
        case .error:
            return colorWarn
        case .ready, .scanning:
            return colorText
        }
    }

    private var lastSubtitle: String {
        switch heroState {
        case .ready:
            return "Здесь появится результат текущего сеанса."
        case .scanning:
            return "Результат появится после завершения."
        case .clean:
            return "Совпадений не найдено."
        case .found:
            if hiddenWeakCount > 0 {
                return "Слабых совпадений скрыто: \(hiddenWeakCount)."
            }
            return "Файлов: 742, папок: 31."
        case .error:
            return "Часть демо-данных недоступна."
        }
    }

    private func stageFor(_ value: Double) -> String {
        if value < 18 { return "Проверка пакетов" }
        if value < 42 { return "Анализ PE-структуры" }
        if value < 66 { return "Проверка Lua/Luau/JSON" }
        if value < 88 { return "Сканирование памяти" }
        return "Формирование отчёта"
    }

    private func formatDuration(_ value: Double) -> String {
        let total = max(0, Int(value))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func togglePause() {
        guard heroState == .scanning else { return }
        isPaused.toggle()
    }

    private func stopScan() {
        guard heroState == .scanning else { return }
        scanTask?.cancel()
        scanTask = nil
        isPaused = false
        heroState = .ready
        progress = 0
        filesScanned = 0
        elapsed = 0
        speed = 0
        currentPath = "Ожидание запуска"
        showToast("Проверка остановлена")
    }

    private func startScan() {
        scanTask?.cancel()
        heroState = .scanning
        isPaused = false
        progress = 0
        filesScanned = 0
        elapsed = 0
        speed = 0
        copied = false
        currentPath = "Проверка пакетов и файлов…"

        let demoPaths = [
            "/storage/emulated/0/Download/Delta/DeltaExecutor.exe",
            "/storage/emulated/0/Download/workspace/autoexec.lua",
            "/storage/emulated/0/Download/tools/workspace",
            "/storage/emulated/0/Android/data/com.roblox.client/files/",
            "/storage/emulated/0/Download/random.apk",
            "/storage/emulated/0/Documents/config.json"
        ]

        scanTask = Task { @MainActor in
            for step in 1...20 {
                while isPaused {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    if Task.isCancelled { return }
                }

                try? await Task.sleep(nanoseconds: 70_000_000)
                if Task.isCancelled { return }

                progress = Double(step) / 20.0
                elapsed = Double(step) * 0.07
                filesScanned = step * 37
                speed = Int(Double(filesScanned) / max(elapsed, 0.01))
                currentPath = demoPaths[(step - 1) % demoPaths.count]
            }

            heroState = .found
            currentPath = "Завершено: /storage/emulated/0 (демо)"

            try? await Task.sleep(nanoseconds: 280_000_000)
            if Task.isCancelled { return }

            withAnimation(.easeInOut(duration: 0.25)) {
                tab = .report
            }
        }
    }

    private func buildReport() -> String {
        var lines: [String] = []
        lines.append("=== TRACE 3.2.1 — iOS DEMO ===")
        lines.append("Статус: НАЙДЕНЫ СОВПАДЕНИЯ (\(visibleFindings.count))")
        lines.append("Файлов проверено: 742")
        lines.append("Папок проверено: 31")
        lines.append("Ошибок доступа: 0")
        lines.append("Показаны слабые совпадения: \(showWeak ? "да" : "нет")")
        if hiddenWeakCount > 0 {
            lines.append("Слабых скрыто: \(hiddenWeakCount)")
        }
        lines.append("")

        let files = visibleFindings.filter { !$0.isPackage }
        let packages = visibleFindings.filter { $0.isPackage }

        if !files.isEmpty {
            lines.append("--- ФАЙЛЫ И ПАПКИ ---")
            for file in files {
                lines.append("\(file.path)  [\(file.score)/100]  \(file.category)")
                for reason in file.reasons {
                    lines.append("  • \(reason)")
                }
            }
            lines.append("")
        }

        if !packages.isEmpty {
            lines.append("--- ПАКЕТЫ ---")
            for pkg in packages {
                lines.append("\(pkg.path) | \(pkg.label ?? "") | \(pkg.score)/100")
                for reason in pkg.reasons {
                    lines.append("  • \(reason)")
                }
            }
            lines.append("")
        }

        lines.append("Демо: реальный скан памяти и пакетов доступен в Android-сборке.")
        return lines.joined(separator: "\n")
    }

    private func copyReport() {
        UIPasteboard.general.string = buildReport()
        withAnimation(.easeInOut(duration: 0.2)) {
            copied = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation(.easeInOut(duration: 0.2)) {
                copied = false
            }
        }
    }

    private func showToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toast = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if toast == message {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toast = nil
                }
            }
        }
    }
}

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(colorAccent)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(colorCard)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(colorBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct TopographyView: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 0, h > 0 else { return }

            for i in 0..<9 {
                var path = Path()
                let baseY = h * (0.2 + Double(i) * 0.08)
                path.move(to: CGPoint(x: 0, y: baseY))

                for x in 0...20 {
                    let px = w * Double(x) / 20.0
                    let py = baseY + sin(Double(x) * 0.55 + Double(i) * 0.4) * h * 0.025
                    path.addLine(to: CGPoint(x: px, y: py))
                }

                context.stroke(
                    path,
                    with: .color(Color(hex: 0x5F8C70).opacity(0.35)),
                    lineWidth: 0.8
                )
            }

            for i in 0..<8 {
                let cx = w * 0.55
                let cy = h * 0.5
                let rx = w * (0.10 + Double(i) * 0.055)
                let ry = h * (0.07 + Double(i) * 0.05)
                let rect = CGRect(
                    x: cx - rx,
                    y: cy - ry,
                    width: rx * 2,
                    height: ry * 2
                )

                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(Color(hex: 0x5F8C70).opacity(0.5)),
                    lineWidth: 0.9
                )
            }

            var line = Path()
            line.move(to: CGPoint(x: w * 0.15, y: h * 0.85))
            line.addCurve(
                to: CGPoint(x: w * 0.85, y: h * 0.25),
                control1: CGPoint(x: w * 0.35, y: h * 0.35),
                control2: CGPoint(x: w * 0.55, y: h * 0.75)
            )

            context.stroke(
                line,
                with: .color(colorAccent),
                lineWidth: 1.4
            )
        }
    }
}

private extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}
