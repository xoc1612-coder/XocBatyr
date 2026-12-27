import SwiftUI
import UIKit
import Foundation
import Dispatch
import UniformTypeIdentifiers
import Compression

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

private enum ScanSource: Hashable {
    case demo
    case files
}

struct ContentView: View {
    @State private var tab: AppTab = .scan
    @State private var heroState: HeroState = .ready
    @State private var progress: Double = 0
    @State private var filesScanned = 0
    @State private var dirsScanned = 0
    @State private var elapsed = 0.0
    @State private var speed = 0
    @State private var showWeak = false
    @State private var selectedScope = 0
    @State private var reportQuery = ""
    @State private var reportFilter: ReportFilter = .all
    @State private var glowPulse = false
    @State private var copiedSummary = false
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
    @State private var scanSource: ScanSource = .files
    @StateObject private var pickerHost = DocumentPickerHost()
    @State private var pickerNote = ""
    @State private var traceDemoItems: [DocItem] = []
    @State private var selectedURLs: [URL] = []
    @State private var selectedLabel = ""
    @State private var realFindings: [Finding]?
    @State private var realControl: ScanControl?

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
        .onOpenURL { url in
            pickerNote = "Открыто: \(url.path)"
            applySelection([url])
        }
        .onChange(of: showWeak) { _ in
            syncHeroWithFindings()
        }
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

            Text("iOS")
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
                badge: hasReport && !visibleFindings.isEmpty ? "\(visibleFindings.count)" : nil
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
                    subtitle: "Проверка следов читов Roblox на этом iPhone.",
                    date: dateLabel
                )

                sourcePicker

                if scanSource == .files {
                    realFilePickerCard
                }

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
        .onAppear {
            refreshTraceDemo()
        }
    }

    private var sourcePicker: some View {
        HStack(spacing: 8) {
            sourceButton("Демо", source: .demo)
            sourceButton("Файлы iPhone", source: .files)
        }
    }

    private func sourceButton(_ title: String, source: ScanSource) -> some View {
        let selected = scanSource == source
        return Button {
            if scanSource != source {
                scanTask?.cancel()
                scanTask = nil
                realControl?.cancel()
                realControl = nil
                scanSource = source
                realFindings = source == .files ? [] : nil
                heroState = .ready
                isPaused = false
                progress = 0
                filesScanned = 0
                dirsScanned = 0
                elapsed = 0
                speed = 0
                copied = false
                currentPath = "Ожидание запуска"
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(selected ? colorAccentDark : colorText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? colorAccent : colorCard)
                .overlay(
                    RoundedRectangle(cornerRadius: 11)
                        .stroke(selected ? colorAccent : colorBorder, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title)
    }

    private var realFilePickerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Реальная проверка файлов")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(colorText)

            Text("Без пикера: скопируй файлы в «Файлы» → «На iPhone» → «TRACE Demo» и нажми «Начать проверку». Ещё варианты: «Поделиться» → «TRACE» в «Файлах» или «Выбрать файлы» — он копирует выбранные файлы внутрь приложения и работает при любой подписи.")
                .font(.system(size: 11))
                .foregroundColor(colorMuted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button("Выбрать папку") {
                    openImporter(folder: true)
                }
                .buttonStyle(OutlineButtonStyle())

                Button("Выбрать файлы") {
                    openImporter(folder: false)
                }
                .buttonStyle(OutlineButtonStyle())
            }

            if !selectedLabel.isEmpty {
                Text("Выбрано: \(selectedLabel)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(colorAccent)
                    .lineLimit(2)
            } else {
                Text("Без выбора проверяется папка TRACE Demo в «Файлах».")
                    .font(.system(size: 10))
                    .foregroundColor(colorMuted)
            }

            if !pickerNote.isEmpty {
                Text(pickerNote)
                    .font(.system(size: 10))
                    .foregroundColor(colorMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Rectangle()
                .fill(colorBorder)
                .frame(height: 1)

            HStack {
                Text("Папка TRACE Demo внутри приложения")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(colorText)

                Spacer()

                Button("Обновить") {
                    refreshTraceDemo()
                    showToast("Список обновлён")
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(colorAccent)
            }

            if traceDemoItems.isEmpty {
                Text("Пусто. Открой «Файлы» → «На iPhone» → «TRACE Demo», скопируй туда файлы или папки (например, из «Загрузок») и нажми «Обновить». Эта папка проверяется кнопкой «Начать проверку» без системного пикера.")
                    .font(.system(size: 10))
                    .foregroundColor(colorMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(traceDemoItems.prefix(20))) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                                .font(.system(size: 11))
                                .foregroundColor(colorAccent)
                            Text(item.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(colorText)
                                .lineLimit(1)
                            Spacer()
                            Text(item.detail)
                                .font(.system(size: 10))
                                .foregroundColor(colorMuted)
                        }
                    }

                    if traceDemoItems.count > 20 {
                        Text("…и ещё \(traceDemoItems.count - 20)")
                            .font(.system(size: 10))
                            .foregroundColor(colorMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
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
                                colors: [Color(hex: 0x6FA77B), colorAccent, Color(hex: 0xE7F2EC)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, min(geo.size.width, geo.size.width * progress)))
                        .shadow(color: colorAccent.opacity(glowPulse ? 0.95 : 0.35), radius: glowPulse ? 10 : 4)
                        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: glowPulse)
                }
            }
            .frame(height: 6)
            .opacity(heroState == .scanning ? 1 : 0)
            .onAppear { glowPulse = true }

            HStack(spacing: 6) {
                Text(statusLine)
                    .font(.system(size: 11))
                    .foregroundColor(colorMuted)
                Spacer(minLength: 4)
                if heroState == .scanning {
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(colorAccent)
                }
            }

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
            scopeRow(index: 0, icon: "bolt.fill", title: "Быстрая", subtitle: "Загрузки, документы, кэш и Roblox")
            scopeRow(index: 1, icon: "internaldrive", title: "Вся память", subtitle: "Все доступные файлы на телефоне")
            scopeRow(index: 2, icon: "folder", title: "Своя папка", subtitle: "Выбранная папка и её подпапки")
            scopeRow(index: 3, icon: "doc", title: "Один файл", subtitle: "Выбери файл и проверь только его")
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
        index: Int,
        icon: String,
        title: String,
        subtitle: String
    ) -> some View {
        let selected = selectedScope == index
        return Button {
            selectedScope = index
            switch index {
            case 0:
                selectedURLs = []
                selectedLabel = ""
                pickerNote = ""
                showToast("Быстрая проверка: папка TRACE Demo")
            case 1:
                if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    selectedURLs = [docs]
                    selectedLabel = docs.lastPathComponent
                }
                showToast("Проверка всей доступной памяти")
            case 2:
                openImporter(folder: true)
            default:
                openImporter(folder: false)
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

            if hasReport {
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
                    subtitle: scanSource == .files ? "Находки проверки файлов." : "Находки текущего демо-сеанса.",
                    date: dateLabel
                )

                if hasReport {
                    reportSummary

                    weakToggleRow

                    reportSearchBar
                    reportFilterRow

                    HStack(alignment: .firstTextBaseline) {
                        Text("Находки")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(colorText)
                        Spacer()
                        Text("\(displayFindings.count)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(colorAccent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(colorCardAlt)
                            .clipShape(Capsule())
                    }

                    if displayFindings.isEmpty {
                        emptyState(
                            icon: "checkmark.shield",
                            title: visibleFindings.isEmpty ? "Совпадений нет" : "Ничего не найдено",
                            message: visibleFindings.isEmpty
                                ? (hiddenWeakCount > 0
                                    ? "Включи слабые совпадения, чтобы увидеть находки с низкой достоверностью."
                                    : "Проверка не нашла подозрительных совпадений.")
                                : "Измени запрос или фильтр."
                        )
                    } else {
                        ForEach(displayFindings) { finding in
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

                    Button {
                        UIPasteboard.general.string = buildShortSummary()
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        withAnimation(.easeInOut(duration: 0.2)) { copiedSummary = true }
                        showToast("Краткая сводка скопирована")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation(.easeInOut(duration: 0.2)) { copiedSummary = false }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: copiedSummary ? "checkmark" : "list.bullet.rectangle")
                            Text(copiedSummary ? "Сводка скопирована" : "Краткая сводка без путей")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(colorAccent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(colorCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(colorBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(PressableButtonStyle())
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

    private var reportSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(colorMuted)
            TextField("Поиск по пути, категории, причине", text: $reportQuery)
                .font(.system(size: 13))
                .foregroundColor(colorText)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            if !reportQuery.isEmpty {
                Button {
                    reportQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(colorMuted)
                }
                .accessibilityLabel("Очистить поиск")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var reportFilterRow: some View {
        HStack(spacing: 8) {
            ForEach(ReportFilter.allCases, id: \.self) { filter in
                let selected = reportFilter == filter
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        reportFilter = filter
                    }
                } label: {
                    Text(filter.rawValue)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(selected ? colorAccentDark : colorText)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(selected ? colorAccent : colorCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(selected ? colorAccent : colorBorder, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }

    private var reportSummary: some View {
        HStack(spacing: 8) {
            summaryTile(value: "\(visibleFindings.count)", label: "Находок", tone: colorDanger)
            summaryTile(value: "\(filesScanned)", label: "Файлов", tone: colorText)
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
                        Text(finding.category.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(colorAccent)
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
                    subtitle: "Trace 3.3.3 · iOS-демо.",
                    date: nil
                )

                infoCard(
                    icon: "viewfinder",
                    title: "Что это",
                    text: "Мобильный TRACE для проверки следов читов Roblox. Можно выбрать реальную папку или файлы из приложения «Файлы» либо включить демо-набор."
                )

                infoCard(
                    icon: "lock.shield",
                    title: "Ограничение iOS",
                    text: "iOS не даёт читать чужие приложения и системные пакеты. Но выбранные файлы и папки проверяются реально: имена, PE-сигнатуры и импорты, Lua/Luau, JSON, Windows-артефакты и корзины. Можно скопировать файлы в TRACE Demo через «Файлы»."
                )

                infoCard(
                    icon: "hand.raised",
                    title: "Приватность",
                    text: "Всё сканирование идёт только на этом телефоне: ни один файл и ни одна находка никуда не отправляются, сеть не используется. Отчёт и краткая сводка копируются только в буфер обмена по твоему нажатию."
                )

                infoCard(
                    icon: "sparkle.magnifyingglass",
                    title: "Что ищет чекер",
                    text: "Семейства экзекуторов (Delta, Arceus X, Xeno, Solara, Fluxus, Codex, Hydrogen, KRNL и др.) по имени, содержимому и архивам IPA/APK/ZIP: разбор Info.plist, встроенных dylib, Lua-скриптов и autoexec. Плюс PE-импорты, API экзекуторов, байткод Lua/Luau, подозрительные ключи и ссылки на загрузчики."
                )

                infoCard(
                    icon: "iphone.gen2",
                    title: "Советы",
                    text: "Для чистой проверки скопируй в «TRACE Demo» только нужные файлы. Кнопка «Выбрать файлы» копирует выбранное внутрь приложения и работает при любой подписи, а «Выбрать папку» требует прав пикера. Слабые совпадения скрыты по умолчанию — включай тумблер осознанно."
                )

                infoCard(
                    icon: "checklist",
                    title: "Что уже работает",
                    text: "Реальный скан выбранных файлов и папки TRACE Demo, пауза и остановка, прогресс, текущий путь, оценки 0–100, слабые совпадения, отчёт и копирование. Демо-режим показывает примеры находок."
                )

                infoCard(
                    icon: "info.circle",
                    title: "Версия",
                    text: "TRACE 3.3.3 (сборка 333) · iOS · реальный скан выбранных файлов + демо-режим."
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

    private var currentFindings: [Finding] {
        if scanSource == .files {
            return realFindings ?? []
        }
        return allFindings
    }

    private var visibleFindings: [Finding] {
        currentFindings.filter { showWeak || !$0.weak }
    }

    private var displayFindings: [Finding] {
        var list = visibleFindings
        switch reportFilter {
        case .all:
            break
        case .strong:
            list = list.filter { !$0.weak }
        case .weak:
            list = list.filter { $0.weak }
        }
        let query = reportQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            list = list.filter { finding in
                finding.path.lowercased().contains(query) ||
                    finding.category.lowercased().contains(query) ||
                    finding.reasons.contains(where: { $0.lowercased().contains(query) })
            }
        }
        return list
    }

    private func buildShortSummary() -> String {
        var lines: [String] = []
        lines.append("TRACE 3.3.3 — краткая сводка")
        lines.append("Файлов проверено: \(filesScanned), папок: \(dirsScanned)")
        lines.append("Находок: \(visibleFindings.count), слабых скрыто: \(hiddenWeakCount)")
        if visibleFindings.isEmpty {
            lines.append("Статус: ЧИСТО")
        } else {
            var byCategory: [String: Int] = [:]
            for finding in visibleFindings {
                byCategory[finding.category, default: 0] += 1
            }
            for (category, count) in byCategory.sorted(by: { $0.value > $1.value }) {
                lines.append("• \(category): \(count)")
            }
            let strongCount = visibleFindings.filter { !$0.weak }.count
            lines.append("Сильных: \(strongCount), слабых: \(visibleFindings.count - strongCount)")
        }
        lines.append("Личные пути скрыты.")
        return lines.joined(separator: "\n")
    }

    private var hiddenWeakCount: Int {
        showWeak ? 0 : currentFindings.filter { $0.weak }.count
    }

    private var hasReport: Bool {
        heroState == .found || heroState == .clean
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
            return "Файлов: \(filesScanned), папок: \(dirsScanned)."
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
        let newValue = !isPaused
        isPaused = newValue
        if scanSource == .files {
            realControl?.setPaused(newValue)
        }
    }

    private func stopScan() {
        guard heroState == .scanning else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        scanTask?.cancel()
        scanTask = nil
        realControl?.cancel()
        realControl = nil
        isPaused = false
        heroState = .ready
        progress = 0
        filesScanned = 0
        dirsScanned = 0
        elapsed = 0
        speed = 0
        currentPath = "Ожидание запуска"
        if scanSource == .files {
            realFindings = []
        }
        showToast("Проверка остановлена")
    }

    private func startScan() {
        if scanSource == .files {
            startRealScan()
            return
        }

        scanTask?.cancel()
        realControl?.cancel()
        realControl = nil
        realFindings = nil
        heroState = .scanning
        isPaused = false
        progress = 0
        filesScanned = 0
        dirsScanned = 31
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

    private func startRealScan() {
        scanTask?.cancel()
        realControl?.cancel()

        let documents = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first
        var roots = selectedURLs
        if roots.isEmpty, let documents {
            roots = [documents]
            refreshTraceDemo()
        }
        guard !roots.isEmpty else {
            showToast("Нет доступных файлов для проверки.")
            return
        }

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let control = ScanControl()
        realControl = control
        realFindings = []
        heroState = .scanning
        isPaused = false
        progress = 0.05
        filesScanned = 0
        dirsScanned = 0
        elapsed = 0
        speed = 0
        copied = false
        currentPath = "Подготовка к проверке файлов…"

        let options = ScanOptions(
            includeDeleted: includeDeleted,
            useCache: useCache,
            browserHistory: browserHistory,
            windowsArtifacts: windowsArtifacts,
            allExtensions: allExtensions
        )
        let started = Date()

        let progressHandler: (Int, String) -> Void = { count, path in
            DispatchQueue.main.async {
                guard heroState == .scanning else { return }
                let now = Date()
                let seconds = max(now.timeIntervalSince(started), 0.1)
                filesScanned = count
                elapsed = now.timeIntervalSince(started)
                speed = Int(Double(count) / seconds)
                currentPath = path
                progress = min(0.95, 0.08 + Double(count) / 350.0)
            }
        }

        scanTask = Task.detached(priority: .userInitiated) {
            let outcome = IOSScanner.scan(
                roots: roots,
                options: options,
                control: control,
                progress: progressHandler
            )
            await MainActor.run {
                if control.isCancelled { return }
                finishRealScan(outcome)
            }
        }
    }

    private func finishRealScan(_ outcome: RealScanOutcome) {
        realControl = nil
        scanTask = nil
        isPaused = false
        realFindings = outcome.findings
        filesScanned = outcome.filesScanned
        dirsScanned = outcome.dirsScanned
        elapsed = outcome.elapsed
        speed = outcome.filesScanned > 0
            ? Int(Double(outcome.filesScanned) / max(outcome.elapsed, 0.1))
            : 0
        progress = 1
        currentPath = "Завершено: \(outcome.rootLabel)"
        let visible = showWeak ? outcome.findings : outcome.findings.filter { !$0.weak }
        heroState = visible.isEmpty ? .clean : .found
        UINotificationFeedbackGenerator().notificationOccurred(visible.isEmpty ? .success : .warning)

        if outcome.filesScanned == 0 {
            showToast("Файлы не найдены. Выбери папку или добавь файлы в TRACE Demo через «Файлы».")
        }

        withAnimation(.easeInOut(duration: 0.25)) {
            tab = .report
        }
    }

    private func refreshTraceDemo() {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else {
            traceDemoItems = []
            return
        }
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        let urls = (try? fm.contentsOfDirectory(
            at: docs,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        )) ?? []
        let items = urls.compactMap { url -> DocItem? in
            let values = try? url.resourceValues(forKeys: Set(keys))
            let isDir = values?.isDirectory ?? false
            return DocItem(
                name: url.lastPathComponent,
                isDirectory: isDir,
                size: Int64(values?.fileSize ?? 0)
            )
        }
        traceDemoItems = items.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func openImporter(folder: Bool) {
        pickerNote = folder
            ? "Открываю пикер папки: зайди в нужную папку и нажми «Открыть»."
            : "Открываю пикер файлов (копия в приложение)…"
        pickerHost.onPick = { urls in
            if folder {
                pickerNote = "Получена папка: \(urls.map { $0.lastPathComponent }.joined(separator: ", "))"
            } else {
                pickerNote = "Скопировано файлов: \(urls.count)"
            }
            applySelection(urls)
        }
        pickerHost.onCancel = {
            pickerNote = "Выбор отменён."
        }
        if !pickerHost.present(folder: folder) {
            pickerNote = "Не удалось открыть пикер: нет активного окна."
            showToast("Не удалось открыть пикер")
        }
    }

    private func applySelection(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        selectedURLs = urls
        if urls.count == 1 {
            selectedLabel = urls[0].lastPathComponent
        } else {
            selectedLabel = "\(urls.count) файлов/папок"
        }
        scanSource = .files
        realFindings = []
        if heroState != .scanning {
            heroState = .ready
            progress = 0
            filesScanned = 0
            dirsScanned = 0
            elapsed = 0
            speed = 0
            currentPath = "Выбрано: \(selectedLabel)"
        }
        showToast("Выбрано: \(selectedLabel)")
    }

    private func syncHeroWithFindings() {
        guard scanSource == .files else { return }
        guard heroState == .found || heroState == .clean else { return }
        heroState = visibleFindings.isEmpty ? .clean : .found
    }

    private func buildReport() -> String {
        var lines: [String] = []
        lines.append("=== TRACE 3.3.3 (сборка 333) — iOS ===")
        if visibleFindings.isEmpty {
            lines.append("Статус: ЧИСТО")
        } else {
            lines.append("Статус: НАЙДЕНЫ СОВПАДЕНИЯ (\(visibleFindings.count))")
        }
        lines.append("Файлов проверено: \(filesScanned)")
        lines.append("Папок проверено: \(dirsScanned)")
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

        lines.append("iOS: проверяются выбранные файлы и папка TRACE Demo; системные пакеты и данные других приложений недоступны.")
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

private struct ScanOptions {
    let includeDeleted: Bool
    let useCache: Bool
    let browserHistory: Bool
    let windowsArtifacts: Bool
    let allExtensions: Bool
}

private final class ScanControl {
    private let lock = NSLock()
    private var paused = false
    private var cancelled = false

    func setPaused(_ value: Bool) {
        lock.lock()
        paused = value
        lock.unlock()
    }

    var isPaused: Bool {
        lock.lock()
        defer { lock.unlock() }
        return paused
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func waitIfPaused() {
        while isPaused && !isCancelled {
            Thread.sleep(forTimeInterval: 0.08)
        }
    }
}

private enum ReportFilter: String, CaseIterable {
    case all = "Все"
    case strong = "Сильные"
    case weak = "Слабые"
}

private struct DocItem: Identifiable {
    let id = UUID()
    let name: String
    let isDirectory: Bool
    let size: Int64

    var detail: String {
        if isDirectory {
            return "папка"
        }
        if size < 1024 {
            return "\(size) Б"
        }
        if size < 1024 * 1024 {
            return String(format: "%.1f КБ", Double(size) / 1024.0)
        }
        return String(format: "%.1f МБ", Double(size) / (1024.0 * 1024.0))
    }
}

private final class DocumentPickerHost: NSObject, ObservableObject, UIDocumentPickerDelegate {
    var onPick: (([URL]) -> Void)?
    var onCancel: (() -> Void)?

    func present(folder: Bool) -> Bool {
        let controller: UIDocumentPickerViewController
        if folder {
            controller = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
            controller.allowsMultipleSelection = false
            controller.directoryURL = FileManager.default.urls(
                for: .documentDirectory,
                in: .userDomainMask
            ).first
        } else {
            controller = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
            controller.allowsMultipleSelection = true
        }
        controller.delegate = self
        controller.shouldShowFileExtensions = true
        guard let top = Self.topViewController() else { return false }
        top.present(controller, animated: true)
        return true
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        onPick?(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        onCancel?()
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
        let active = scenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
        let fallback = scenes.compactMap { $0 as? UIWindowScene }.first
        guard let scene = active ?? fallback else { return nil }
        let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

private struct RealScanOutcome {
    let findings: [Finding]
    let filesScanned: Int
    let dirsScanned: Int
    let errors: Int
    let elapsed: TimeInterval
    let rootLabel: String
}

private enum IOSScanner {
    private static let strongThreshold = 50
    private static let weakThreshold = 20
    private static let maxPEBytes = 4 * 1024 * 1024
    private static let maxTextBytes = 256 * 1024
    private static let maxOtherBytes = 128 * 1024

    private struct Family {
        let name: String
        let tokens: [String]
        let nameScore: Int
        let contentScore: Int
    }

    private static let families: [Family] = [
        Family(name: "Xeno", tokens: ["xeno"], nameScore: 45, contentScore: 30),
        Family(name: "Solara", tokens: ["solara"], nameScore: 45, contentScore: 30),
        Family(name: "Wave", tokens: ["wave"], nameScore: 30, contentScore: 10),
        Family(name: "Swift", tokens: ["swift"], nameScore: 30, contentScore: 10),
        Family(name: "Delta", tokens: ["delta"], nameScore: 45, contentScore: 30),
        Family(name: "Matcha", tokens: ["matcha"], nameScore: 40, contentScore: 30),
        Family(name: "Summit X", tokens: ["summit x", "summitx", "summit-x", "summit"], nameScore: 40, contentScore: 30),
        Family(name: "Fluxus", tokens: ["fluxus"], nameScore: 45, contentScore: 30),
        Family(name: "JJSploit", tokens: ["jjsploit", "jj sploit"], nameScore: 45, contentScore: 30),
        Family(name: "KRNL", tokens: ["krnl"], nameScore: 45, contentScore: 30),
        Family(name: "Synapse", tokens: ["synapse"], nameScore: 45, contentScore: 30),
        Family(name: "Arceus X", tokens: ["arceus"], nameScore: 45, contentScore: 30),
        Family(name: "Codex", tokens: ["codex"], nameScore: 40, contentScore: 30),
        Family(name: "Hydrogen", tokens: ["hydrogen"], nameScore: 40, contentScore: 30),
        Family(name: "Vegax", tokens: ["vegax"], nameScore: 35, contentScore: 25),
        Family(name: "Trigon", tokens: ["trigon"], nameScore: 35, contentScore: 25),
        Family(name: "Evon", tokens: ["evon"], nameScore: 35, contentScore: 25),
        Family(name: "Script-Ware", tokens: ["script-ware", "scriptware"], nameScore: 40, contentScore: 30),
        Family(name: "Cryptic", tokens: ["cryptic"], nameScore: 35, contentScore: 25),
        Family(name: "Opiumware", tokens: ["opiumware"], nameScore: 35, contentScore: 25),
        Family(name: "Evelyn", tokens: ["evelyn"], nameScore: 30, contentScore: 20),
        Family(name: "Sirius", tokens: ["sirius"], nameScore: 40, contentScore: 30),
        Family(name: "Owl Hub", tokens: ["owlhub", "owl hub"], nameScore: 30, contentScore: 20),
        Family(name: "Infinite Yield", tokens: ["infinite yield", "infiniteyield"], nameScore: 30, contentScore: 25),
        Family(name: "Rayfield", tokens: ["rayfield"], nameScore: 25, contentScore: 25)
    ]

    private static let nameTokens: [(String, Int)] = [
        ("script", 15),
        (".lua", 25),
        (".luau", 25),
        (".apk", 20),
        (".ipa", 15),
        (".deb", 15),
        (".dylib", 15),
        ("autoexec", 30),
        ("workspace", 20),
        ("executor", 25),
        ("injector", 25),
        ("exploit", 20),
        ("mod menu", 25),
        ("key system", 20)
    ]

    private static let textTokens: [(String, Int)] = [
        ("loadstring", 18),
        ("getgenv", 16),
        ("getrenv", 12),
        ("getsenv", 12),
        ("hookfunction", 16),
        ("hookmetamethod", 16),
        ("getrawmetatable", 16),
        ("setrawmetatable", 12),
        ("setreadonly", 12),
        ("isreadonly", 10),
        ("make_writeable", 12),
        ("checkcaller", 12),
        ("getnamecallmethod", 10),
        ("setnamecallmethod", 12),
        ("firetouchinterest", 12),
        ("fireclickdetector", 12),
        ("firesignal", 10),
        ("queue_on_teleport", 12),
        ("queueteleport", 12),
        ("setclipboard", 8),
        ("getconnections", 14),
        ("getgc", 10),
        ("getinstances", 10),
        ("getnilinstances", 10),
        ("getloadedmodules", 10),
        ("getactors", 10),
        ("getcustomasset", 12),
        ("secure_call", 10),
        ("getscriptclosure", 10),
        ("getscriptbytecode", 12),
        ("decompile", 10),
        ("lz4compress", 10),
        ("lz4decompress", 10),
        ("script_key", 14),
        ("scriptkey", 12),
        ("key system", 12),
        ("keysystem", 12),
        ("hwid", 10),
        ("autoexec", 10),
        ("workspace", 6),
        ("executor", 12),
        ("injector", 12),
        ("exploit", 10),
        ("speed hack", 15),
        ("walkspeed", 12),
        ("jumppower", 12),
        ("infinite jump", 12),
        ("fly hack", 12),
        ("noclip", 10),
        ("god mode", 12),
        ("aimbot", 12),
        ("game:httpget", 12),
        ("game:httppost", 10),
        ("webhook", 14),
        ("discord.com/api/webhooks", 20),
        ("iscclosure", 10),
        ("newcclosure", 10),
        ("syn.request", 8),
        ("script", 5)
    ]

    private static let peTokens: [(String, Int)] = [
        ("writeprocessmemory", 20),
        ("readprocessmemory", 12),
        ("virtualallocex", 16),
        ("createremotethread", 20),
        ("openprocess", 6),
        ("ntreadvirtualmemory", 12),
        ("ntwritevirtualmemory", 20),
        ("ntcreatethreadex", 18),
        ("ntallocatevirtualmemory", 10),
        ("queueuserapc", 16),
        ("setwindowshookexa", 14),
        ("setwindowshookexw", 14),
        ("ldrloaddll", 12),
        ("rtlcreateuserthread", 16),
        ("lual_loadbuffer", 20),
        ("lual_newstate", 14),
        ("lua_pcall", 10),
        ("lual_loadstring", 18),
        ("lual_loadfile", 12),
        ("mobilesubstrate", 12),
        ("substrate", 10),
        ("cydia", 8),
        ("frida", 10),
        ("dobby", 10),
        ("ellekit", 8),
        ("libhooker", 8),
        ("loadstring", 12),
        ("getgenv", 12),
        ("autoexec", 8)
    ]

    private static let windowsNames: Set<String> = [
        "usrclass.dat",
        "ntuser.dat",
        "desktop.ini"
    ]

    static func scan(
        roots: [URL],
        options: ScanOptions,
        control: ScanControl,
        progress: @escaping (Int, String) -> Void
    ) -> RealScanOutcome {
        let started = Date()
        let fm = FileManager.default
        var findings: [Finding] = []
        var files = 0
        var dirs = 0
        var errors = 0

        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .nameKey]
        let keySet = Set(keys)
        var lastProgress = Date.distantPast

        func report(_ path: String, force: Bool = false) {
            let now = Date()
            if force || now.timeIntervalSince(lastProgress) > 0.15 {
                lastProgress = now
                progress(files, path)
            }
        }

        for root in roots {
            if control.isCancelled { break }

            let didStart = root.startAccessingSecurityScopedResource()
            defer {
                if didStart {
                    root.stopAccessingSecurityScopedResource()
                }
            }

            var isDirectory: ObjCBool = false
            let exists = fm.fileExists(atPath: root.path, isDirectory: &isDirectory)
            let values = try? root.resourceValues(forKeys: keySet)
            let rootIsDirectory = (exists && isDirectory.boolValue) || values?.isDirectory == true

            if rootIsDirectory {
                var stack: [URL] = [root]
                while let currentDir = stack.popLast() {
                    if control.isCancelled { break }
                    control.waitIfPaused()
                    if control.isCancelled { break }

                    var children: [URL]?
                    var coordError: NSError?
                    NSFileCoordinator().coordinate(
                        readingItemAt: currentDir,
                        options: [],
                        error: &coordError
                    ) { coordinatedURL in
                        children = try? fm.contentsOfDirectory(
                            at: coordinatedURL,
                            includingPropertiesForKeys: keys,
                            options: []
                        )
                    }

                    guard let childURLs = children else {
                        errors += 1
                        continue
                    }

                    for url in childURLs {
                        if control.isCancelled { break }
                        let itemValues = try? url.resourceValues(forKeys: keySet)
                        if itemValues?.isDirectory == true {
                            dirs += 1
                            if let finding = analyzeDirectory(url: url, options: options) {
                                findings.append(finding)
                            }
                            report(url.path)
                            stack.append(url)
                        } else {
                            files += 1
                            if let finding = analyzeFile(url: url, options: options) {
                                findings.append(finding)
                            }
                            report(url.path)
                        }
                    }
                }
            } else if exists || values?.isRegularFile == true {
                files += 1
                if let finding = analyzeFile(url: root, options: options) {
                    findings.append(finding)
                }
                report(root.path, force: true)
            } else {
                errors += 1
            }
        }

        let elapsed = max(Date().timeIntervalSince(started), 0.01)
        report(files > 0 ? "Готово" : "Файлы не найдены", force: true)

        let sorted = findings.sorted { lhs, rhs in
            if lhs.score == rhs.score {
                return lhs.path.localizedCaseInsensitiveCompare(rhs.path) == .orderedAscending
            }
            return lhs.score > rhs.score
        }
        var seenPaths = Set<String>()
        let deduped = sorted.filter { seenPaths.insert($0.path).inserted }
        let rootLabel = roots.count == 1
            ? roots[0].lastPathComponent
            : "\(roots.count) источник(ов)"

        return RealScanOutcome(
            findings: deduped,
            filesScanned: files,
            dirsScanned: dirs,
            errors: errors,
            elapsed: elapsed,
            rootLabel: rootLabel
        )
    }

    private static func analyzeDirectory(url: URL, options: ScanOptions) -> Finding? {
        let lowerPath = url.path.lowercased()
        if !options.includeDeleted && isDeletedPath(lowerPath) {
            return nil
        }

        let name = url.lastPathComponent
        let evidence = nameEvidence(name, isDirectory: true)
        var score = evidence.score
        var reasons = evidence.reasons
        let family = evidence.family

        if options.includeDeleted && isDeletedPath(lowerPath) {
            score += 15
            reasons.append("Корзина: удалённые файлы")
        }
        if options.useCache && (lowerPath.contains("/cache/") || lowerPath.contains("/.cache/")) {
            score += 8
            reasons.append("Кэш")
        }
        if options.browserHistory && name.lowercased().contains("browser") {
            score += 10
            reasons.append("Браузерные данные")
        }
        if options.windowsArtifacts && name.lowercased() == "shellbags" {
            score += 35
            reasons.append("Windows ShellBags")
        }

        let clamped = min(100, score)
        if clamped < weakThreshold { return nil }

        return Finding(
            path: url.path,
            label: nil,
            score: clamped,
            category: family ?? "Папка",
            weak: clamped < strongThreshold,
            isPackage: false,
            reasons: unique(reasons)
        )
    }

    private static func analyzeFile(url: URL, options: ScanOptions) -> Finding? {
        let name = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        let lowerName = name.lowercased()
        let lowerPath = url.path.lowercased()

        if !options.includeDeleted && isDeletedPath(lowerPath) {
            return nil
        }

        let nameEvidence = nameEvidence(name, isDirectory: false)
        var score = nameEvidence.score
        var reasons = nameEvidence.reasons
        var family = nameEvidence.family

        if ext == "ipa" || ext == "apk" || ext == "zip" {
            if let archive = analyzeArchive(url: url) {
                score += archive.score
                reasons.append(contentsOf: archive.reasons)
                if family == nil { family = archive.family }
            }
        } else if ext == "exe" || ext == "dll" || ext == "dylib" || ext == "so" || ext == "rbxl" || ext == "rbxm" {
            if let data = readPrefix(url: url, limit: maxPEBytes) {
                let binary = analyzeBinary(data)
                score += binary.score
                reasons.append(contentsOf: binary.reasons)
                if family == nil { family = binary.family }
            }
        } else if ext == "plist" {
            if let data = readPrefix(url: url, limit: maxTextBytes) {
                let info = analyzeInfoPlist(data)
                if info.score > 0 || !info.reasons.isEmpty {
                    score += info.score
                    reasons.append(contentsOf: info.reasons)
                    if family == nil { family = info.family }
                } else if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                    let content = analyzeText(text)
                    score += content.score
                    reasons.append(contentsOf: content.reasons)
                    if family == nil { family = content.family }
                }
            }
        } else if ext == "lua" || ext == "luau" || ext == "json" ||
                    ext == "txt" || ext == "cfg" || ext == "ini" || ext == "xml" ||
                    ext == "log" || ext == "md" || ext == "sh" || ext == "bat" ||
                    ext == "cmd" || ext == "ps1" || ext == "rbxlx" || ext == "rbxmx" {
            if let data = readPrefix(url: url, limit: maxTextBytes),
               let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
                let content = analyzeText(text)
                score += content.score
                reasons.append(contentsOf: content.reasons)
                if family == nil { family = content.family }
            }
        } else if options.allExtensions {
            if let data = readPrefix(url: url, limit: maxOtherBytes),
               let text = String(data: data, encoding: .isoLatin1) {
                let content = analyzeText(text)
                score += min(40, content.score / 2)
                reasons.append(contentsOf: content.reasons.prefix(3))
                if family == nil { family = content.family }
            }
        }

        if options.windowsArtifacts && (windowsNames.contains(lowerName) || ext == "lnk") {
            score += 55
            reasons.append("Windows-артефакт: \(name)")
        }

        if options.browserHistory &&
            (lowerName == "history" || lowerName == "bookmarks" ||
             (ext == "sqlite" && lowerPath.contains("history"))) {
            score += 35
            reasons.append("Файл истории браузера")
        }

        if options.useCache && (lowerPath.contains("/cache/") || lowerPath.contains("/.cache/")) {
            score += 8
            reasons.append("Кэш")
        }

        if options.includeDeleted && isDeletedPath(lowerPath) {
            score += 15
            reasons.append("Корзина: удалённые файлы")
        }

        let clamped = min(100, score)
        if clamped < weakThreshold { return nil }

        let category: String
        if let family {
            category = family
        } else {
            switch ext {
            case "exe", "dll": category = "PE-файл"
            case "lua", "luau": category = "Lua/Luau"
            case "json": category = "JSON-конфиг"
            case "ipa", "apk", "zip": category = "Архив"
            default: category = "Файл"
            }
        }

        return Finding(
            path: url.path,
            label: nil,
            score: clamped,
            category: category,
            weak: clamped < strongThreshold,
            isPackage: false,
            reasons: unique(reasons)
        )
    }

    private static func nameEvidence(
        _ name: String,
        isDirectory: Bool
    ) -> (score: Int, reasons: [String], family: String?) {
        let lower = name.lowercased()
        var score = 0
        var reasons: [String] = []
        var family: String?

        for item in families {
            if item.tokens.contains(where: { lower.contains($0) }) {
                score += isDirectory ? max(1, item.nameScore - 5) : item.nameScore
                reasons.append("Имя: \(item.name)")
                if family == nil { family = item.name }
            }
        }

        for token in nameTokens {
            if lower.contains(token.0) {
                score += isDirectory ? max(1, token.1 - 5) : token.1
                reasons.append("Имя: \(token.0)")
            }
        }

        if lower.contains("executor") || lower.contains("injector") || lower.contains("exploit") {
            if !lower.contains("executor") && !lower.contains("injector") {
                score += 10
                reasons.append("Имя: exploit")
            }
        }

        return (score, unique(reasons), family)
    }

    private static func analyzeText(
        _ text: String
    ) -> (score: Int, reasons: [String], family: String?) {
        let lower = text.lowercased()
        var score = 0
        var reasons: [String] = []
        var family: String?

        for item in families {
            if item.tokens.contains(where: { lower.contains($0) }) {
                score += item.contentScore
                reasons.append("Содержимое: \(item.name)")
                if family == nil { family = item.name }
            }
        }

        var apiScore = 0
        for token in textTokens {
            if lower.contains(token.0) && apiScore < 60 {
                apiScore += token.1
                reasons.append("API/ключ: \(token.0)")
            }
        }
        score += min(apiScore, 60)

        if lower.contains("executor") || lower.contains("injector") || lower.contains("exploit") {
            score += 10
            reasons.append("Упоминание executor/injector/exploit")
        }

        if lower.contains("\u{1B}lua") || lower.contains("\\x1b") || lower.contains("luau") {
            score += 12
            reasons.append("Lua/Luau-байткод или окружение")
        }

        if text.components(separatedBy: "\\x").count > 40 {
            score += 12
            reasons.append("Обфускация Lua (много \\x-последовательностей)")
        }

        if lower.contains("http://") || lower.contains("https://") {
            if lower.contains("pastebin") || lower.contains("discord") || lower.contains("key") || lower.contains("loader") {
                score += 8
                reasons.append("Ссылка на загрузчик/ключ")
            }
        }

        return (score, unique(reasons), family)
    }

    private static func analyzeBinary(
        _ data: Data
    ) -> (score: Int, reasons: [String], family: String?) {
        guard let ascii = String(data: data, encoding: .isoLatin1) else {
            return (0, [], nil)
        }
        let lower = ascii.lowercased()
        var score = 0
        var reasons: [String] = []
        var family: String?

        if data.count >= 64, data[0] == 0x4D, data[1] == 0x5A {
            score += 4
            reasons.append("PE-структура MZ")
            let peOffset = Int(readUInt32(data, at: 0x3C))
            if peOffset > 0, peOffset + 4 <= data.count,
               data[peOffset] == 0x50, data[peOffset + 1] == 0x45 {
                score += 4
                reasons.append("PE-заголовок")
            }
        }

        for item in families {
            if item.tokens.contains(where: { lower.contains($0) }) {
                score += item.contentScore
                reasons.append("Бинарный паттерн: \(item.name)")
                if family == nil { family = item.name }
            }
        }

        var apiScore = 0
        for token in peTokens {
            if lower.contains(token.0) && apiScore < 40 {
                apiScore += token.1
                reasons.append("PE-импорт: \(token.0)")
            }
        }
        score += min(apiScore, 40)

        return (score, unique(reasons), family)
    }

    private struct ZipEntry {
        let name: String
        let method: Int
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private static let maxArchiveEntries = 4000
    private static let maxArchiveListingBytes = 4 * 1024 * 1024
    private static let maxExtractBytes = 1024 * 1024

    private static func analyzeArchive(
        url: URL
    ) -> (score: Int, reasons: [String], family: String?)? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let fileSize = try? handle.seekToEnd(), fileSize >= 22 else { return nil }
        guard let entries = zipEntries(handle: handle, fileSize: Int(fileSize)), !entries.isEmpty else { return nil }

        let names = entries.map { $0.name }
        var score = 0
        var reasons: [String] = ["Архив: \(names.count) записей"]
        var family: String?
        var bundleId = ""

        let filtered = names.filter { !$0.lowercased().contains("libswift") }
        let joined = filtered.joined(separator: "\n").lowercased()

        for item in families where family == nil {
            if item.tokens.contains(where: { joined.contains($0) }) {
                family = item.name
                score += 30
                reasons.append("Архив: \(item.name)")
            }
        }

        if let plistEntry = entries.first(where: { isAppInfoPlist($0.name) }),
           let data = extractEntry(handle: handle, entry: plistEntry) {
            let info = analyzeInfoPlist(data)
            bundleId = info.bundleId ?? ""
            score += info.score
            reasons.append(contentsOf: info.reasons)
            if family == nil { family = info.family }
        }

        let customDylibs = filtered.filter { name in
            let lower = name.lowercased()
            guard lower.hasSuffix(".dylib") else { return false }
            let base = (lower as NSString).lastPathComponent
            if base.hasPrefix("libswift") || base.hasPrefix("libobjc") || base.hasPrefix("libc++")
                || base.hasPrefix("libsystem") || base.hasPrefix("libxpc") {
                return false
            }
            return true
        }
        if !customDylibs.isEmpty {
            score += 20
            let short = customDylibs.prefix(3).map { ($0 as NSString).lastPathComponent }
            reasons.append("Встроенные dylib: \(short.joined(separator: ", "))")
            if family == nil {
                let dylibJoined = customDylibs.joined(separator: "\n").lowercased()
                for item in families where family == nil {
                    if item.tokens.contains(where: { dylibJoined.contains($0) }) {
                        family = item.name
                        score += 15
                        reasons.append("dylib: \(item.name)")
                    }
                }
            }
        }

        if joined.contains("embedded.mobileprovision") {
            reasons.append("Архив: sideload-приложение (embedded.mobileprovision)")
        }
        if joined.contains("androidmanifest.xml") {
            reasons.append("Архив: APK-пакет")
        }

        let luaCount = filtered.filter {
            let lower = $0.lowercased()
            return lower.hasSuffix(".lua") || lower.hasSuffix(".luau")
        }.count
        if luaCount > 0 {
            score += luaCount >= 3 ? 25 : 15
            reasons.append("Архив: Lua-скриптов \(luaCount)")
        }
        if joined.contains("autoexec") {
            score += 12
            reasons.append("Архив: autoexec")
        }
        if joined.contains("/workspace/") {
            score += 8
            reasons.append("Архив: workspace")
        }
        let isRobloxBundle = bundleId.lowercased().hasPrefix("com.roblox")
        if !(isRobloxBundle && family != nil), joined.contains("roblox") {
            score += 6
            reasons.append("Архив: Roblox-клиент")
        }

        let total = min(85, score)
        if total < 15 { return nil }
        return (total, unique(reasons), family)
    }

    private static func isAppInfoPlist(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasPrefix("payload/") && lower.hasSuffix(".app/info.plist")
    }

    private static func zipEntries(handle: FileHandle, fileSize: Int) -> [ZipEntry]? {
        guard fileSize >= 22 else { return nil }
        let tailSize = min(fileSize, 66_000)
        guard (try? handle.seek(toOffset: UInt64(fileSize - tailSize))) != nil,
              let tail = try? handle.read(upToCount: tailSize) else { return nil }

        var eocd = -1
        var index = tail.count - 22
        while index >= 0 {
            let p = tail.startIndex + index
            if tail[p] == 0x50, tail[p + 1] == 0x4B, tail[p + 2] == 0x05, tail[p + 3] == 0x06 {
                eocd = index
                break
            }
            index -= 1
        }
        guard eocd >= 0 else { return nil }

        let cdSize = readLE32(tail, at: eocd + 12)
        let cdOffset = readLE32(tail, at: eocd + 16)
        guard cdSize > 0, cdOffset > 0, cdOffset < fileSize else { return nil }

        guard (try? handle.seek(toOffset: UInt64(cdOffset))) != nil,
              let cd = try? handle.read(upToCount: min(cdSize, maxArchiveListingBytes)) else { return nil }

        var entries: [ZipEntry] = []
        var pos = 0
        while pos + 46 <= cd.count, entries.count < maxArchiveEntries {
            let start = cd.startIndex + pos
            guard cd[start] == 0x50, cd[start + 1] == 0x4B, cd[start + 2] == 0x01, cd[start + 3] == 0x02 else { break }
            let method = readLE16(cd, at: pos + 10)
            let compSize = readLE32(cd, at: pos + 20)
            let uncompSize = readLE32(cd, at: pos + 24)
            let nameLen = readLE16(cd, at: pos + 28)
            let extraLen = readLE16(cd, at: pos + 30)
            let commentLen = readLE16(cd, at: pos + 32)
            let localOffset = readLE32(cd, at: pos + 42)
            let nameStart = pos + 46
            let nameEnd = nameStart + nameLen
            guard nameLen > 0, nameEnd <= cd.count else { break }
            let slice = cd.subdata(in: (cd.startIndex + nameStart)..<(cd.startIndex + nameEnd))
            if let name = String(data: slice, encoding: .utf8) ?? String(data: slice, encoding: .isoLatin1) {
                entries.append(ZipEntry(
                    name: name,
                    method: method,
                    compressedSize: compSize,
                    uncompressedSize: uncompSize,
                    localHeaderOffset: localOffset
                ))
            }
            pos = nameEnd + extraLen + commentLen
        }
        return entries.isEmpty ? nil : entries
    }

    private static func readLE16(_ data: Data, at offset: Int) -> Int {
        let start = data.startIndex + offset
        guard offset >= 0, start + 2 <= data.endIndex else { return 0 }
        return Int(data[start]) | (Int(data[start + 1]) << 8)
    }

    private static func readLE32(_ data: Data, at offset: Int) -> Int {
        let start = data.startIndex + offset
        guard offset >= 0, start + 4 <= data.endIndex else { return 0 }
        return Int(data[start])
            | (Int(data[start + 1]) << 8)
            | (Int(data[start + 2]) << 16)
            | (Int(data[start + 3]) << 24)
    }

    private static func extractEntry(handle: FileHandle, entry: ZipEntry) -> Data? {
        guard entry.compressedSize > 0, entry.compressedSize <= 4 * 1024 * 1024,
              entry.uncompressedSize > 0, entry.uncompressedSize <= maxExtractBytes,
              entry.method == 0 || entry.method == 8 else { return nil }
        guard (try? handle.seek(toOffset: UInt64(entry.localHeaderOffset))) != nil,
              let header = try? handle.read(upToCount: 30),
              header.count >= 30,
              header[0] == 0x50, header[1] == 0x4B, header[2] == 0x03, header[3] == 0x04 else { return nil }
        let nameLen = readLE16(header, at: 26)
        let extraLen = readLE16(header, at: 28)
        let dataOffset = UInt64(entry.localHeaderOffset + 30 + nameLen + extraLen)
        guard (try? handle.seek(toOffset: dataOffset)) != nil,
              let raw = try? handle.read(upToCount: entry.compressedSize) else { return nil }
        if entry.method == 0 {
            return raw.prefix(entry.uncompressedSize)
        }
        return inflate(raw, capacity: entry.uncompressedSize)
    }

    private static func inflate(_ data: Data, capacity: Int) -> Data? {
        let outCapacity = max(capacity, 256) + 64
        var out = Data(count: outCapacity)
        let decoded = out.withUnsafeMutableBytes { dst -> Int in
            data.withUnsafeBytes { src -> Int in
                guard let dstPtr = dst.bindMemory(to: UInt8.self).baseAddress,
                      let srcPtr = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(
                    dstPtr,
                    outCapacity,
                    srcPtr,
                    data.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard decoded > 0 else { return nil }
        return out.prefix(decoded)
    }

    private static func analyzeInfoPlist(
        _ data: Data
    ) -> (score: Int, reasons: [String], family: String?, bundleId: String?, displayName: String?) {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else {
            return (0, [], nil, nil, nil)
        }

        let bundleId = (dict["CFBundleIdentifier"] as? String) ?? ""
        let display = (dict["CFBundleDisplayName"] as? String)
            ?? (dict["CFBundleName"] as? String)
            ?? ""
        let exec = (dict["CFBundleExecutable"] as? String) ?? ""
        let lowerId = bundleId.lowercased()
        let lowerDisplay = display.lowercased()
        let lowerExec = exec.lowercased()

        var score = 0
        var reasons: [String] = []
        var family: String?

        if !display.isEmpty {
            reasons.append("Приложение: \(display)")
        }
        if !bundleId.isEmpty {
            reasons.append("Bundle ID: \(bundleId)")
        }

        for item in families where family == nil {
            if item.tokens.contains(where: {
                lowerDisplay.contains($0) || lowerId.contains($0) || lowerExec.contains($0)
            }) {
                family = item.name
                score += 35
                reasons.append("Приложение: \(item.name)")
            }
        }

        let isRobloxId = lowerId.hasPrefix("com.roblox")
        if isRobloxId && family != nil {
            score += 20
            reasons.append("Roblox-клон: \(bundleId)")
        } else if isRobloxId || lowerDisplay.contains("roblox") {
            score += 8
            reasons.append("Roblox-приложение")
        }
        if lowerDisplay.contains("mod") || lowerDisplay.contains("hack") || lowerDisplay.contains("cheat") {
            score += 10
            reasons.append("Название с mod/hack/cheat")
        }

        return (score, unique(reasons), family, bundleId, display)
    }

    private static func isDeletedPath(_ lowerPath: String) -> Bool {
        lowerPath.contains("/.trash") ||
            lowerPath.contains("/$recycle.bin") ||
            lowerPath.contains("/trash/")
    }

    private static func readPrefix(url: URL, limit: Int) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: limit)
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> UInt32 {
        guard offset >= 0, offset + 4 <= data.count else { return 0 }
        var value: UInt32 = 0
        for index in 0..<4 {
            value |= UInt32(data[offset + index]) << UInt32(index * 8)
        }
        return value
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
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
