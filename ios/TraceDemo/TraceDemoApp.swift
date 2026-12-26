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

private let sampleReport = """
=== ROBLOX AUDIT — DEMO ===
Статус: НАЙДЕНЫ СОВПАДЕНИЯ
Файлов проверено: 740
Папок проверено: 21
Ошибок доступа: 0

--- ФАЙЛЫ И ПАПКИ ---
Documents/workspace_demo.lua  [workspace, .lua]

--- ПАКЕТЫ ---
com.roblox.client.mod | Roblox Mod | Roblox-клон: пакет не com.roblox.client
"""

struct ContentView: View {
    @State private var heroState: HeroState = .ready
    @State private var progress: Double = 0
    @State private var filesScanned = 0
    @State private var elapsed = 0.0
    @State private var speed = 0
    @State private var report = ""
    @State private var showSidebar = false
    @State private var showAlert = false
    @State private var alertText = ""
    @State private var scanTask: Task<Void, Never>?

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .leading) {
                colorBg.ignoresSafeArea()

                VStack(spacing: 0) {
                    topBar
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            header
                            Spacer().frame(height: 12)
                            heroCard
                            Spacer().frame(height: 12)
                            statsCard
                            Spacer().frame(height: 14)
                            scopeSection
                            Spacer().frame(height: 10)
                            togglesRow
                            Spacer().frame(height: 14)
                            lastCheckSection
                            Spacer().frame(height: 14)
                            reportSection
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }

                if showSidebar {
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showSidebar = false
                            }
                        }

                    SidebarView { id in
                        handleMenu(id, proxy: proxy)
                    }
                    .frame(width: 230)
                    .transition(.move(edge: .leading))
                    .zIndex(2)
                }
            }
            .preferredColorScheme(.dark)
            .alert(isPresented: $showAlert) {
                Alert(
                    title: Text("TRACE Demo"),
                    message: Text(alertText),
                    dismissButton: .default(Text("Понятно"))
                )
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("//")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(colorAccentDark)
                    .frame(width: 30, height: 30)
                    .background(colorAccent)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 1) {
                    Text("TRACE")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(colorText)
                        .tracking(1)
                    Text("ROBLOX SCANNER")
                        .font(.system(size: 6, weight: .semibold))
                        .foregroundColor(colorMuted)
                        .tracking(1.8)
                }
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showSidebar.toggle()
                }
            } label: {
                Text("☰")
                    .font(.system(size: 22))
                    .foregroundColor(colorText)
                    .padding(8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(colorSidebarBg)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Сканирование")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(colorText)
                Text("Демо-проверка следов читов Roblox на устройстве.")
                    .font(.system(size: 12))
                    .foregroundColor(colorMuted)
            }

            Spacer()

            Text(dateLabel)
                .font(.system(size: 10))
                .foregroundColor(colorMuted)
                .tracking(0.4)
        }
        .padding(.top, 14)
    }

    private var heroCard: some View {
        HStack(alignment: .center, spacing: 4) {
            VStack(alignment: .leading, spacing: 6) {
                Text(heroState.badge)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(heroState.color)
                    .tracking(0.5)

                Text(heroState.title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(colorText)

                Text(heroState.description)
                    .font(.system(size: 12))
                    .foregroundColor(colorMuted)
                    .fixedSize(horizontal: false, vertical: true)

                Button(action: startScan) {
                    HStack(spacing: 6) {
                        Text("▶")
                            .font(.system(size: 11))
                        Text(heroState.buttonTitle)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(colorAccentDark)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(colorAccent)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .disabled(heroState == .scanning)
                .opacity(heroState == .scanning ? 0.55 : 1)
                .padding(.top, 6)
            }

            Spacer(minLength: 4)

            TopographyView()
                .frame(width: 110, height: 140)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [colorCard, colorCardAlt],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var statsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                statColumn("Время", elapsedLabel)
                statColumn("Скорость", speedLabel)
                statColumn("Осталось", heroState == .scanning ? "—" : "0 с")
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(colorBorder)
                    Capsule()
                        .fill(colorAccent)
                        .frame(width: max(0, min(geo.size.width, geo.size.width * progress)))
                }
            }
            .frame(height: 3)
            .opacity(heroState == .scanning ? 1 : 0)

            Text(statusLine)
                .font(.system(size: 11))
                .foregroundColor(colorMuted)
                .tracking(0.3)
        }
        .padding(14)
        .background(colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func statColumn(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(colorMuted)
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(colorText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scopeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Область проверки")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(colorText)

            HStack(alignment: .top, spacing: 8) {
                scopeCard(
                    icon: "⚡",
                    title: "Быстрая",
                    subtitle: "Загрузки, рабочий стол, Temp и Roblox",
                    selected: true
                )
                scopeCard(
                    icon: "▣",
                    title: "Весь компьютер",
                    subtitle: "Все локальные диски",
                    selected: false
                )
                scopeCard(
                    icon: "▯",
                    title: "Своя папка",
                    subtitle: "Выбранный каталог",
                    selected: false
                )
            }
        }
    }

    private func scopeCard(
        icon: String,
        title: String,
        subtitle: String,
        selected: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(icon)
                    .font(.system(size: 15))
                    .foregroundColor(selected ? colorAccent : colorMuted)
                Spacer()
                Text(selected ? "✓" : "○")
                    .font(.system(size: 12))
                    .foregroundColor(selected ? colorAccent : colorMuted)
            }

            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(colorText)
                .lineLimit(2)

            Text(subtitle)
                .font(.system(size: 9.5))
                .foregroundColor(colorMuted)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Color(hex: 0x1B3025) : colorCard)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(selected ? Color(hex: 0x7FC77A) : colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .opacity(selected ? 1 : 0.72)
        .onTapGesture {
            if !selected {
                alertText = "В этой сборке доступна быстрая проверка."
                showAlert = true
            }
        }
    }

    private var togglesRow: some View {
        HStack(spacing: 8) {
            toggleChip("Только изменения", on: true)
            toggleChip("SHA-256 для всех расширений", on: false)
        }
    }

    private func toggleChip(_ text: String, on: Bool) -> some View {
        HStack(spacing: 6) {
            Text("●")
                .font(.system(size: 9))
                .foregroundColor(on ? colorAccent : colorMuted)
            Text(text)
                .font(.system(size: 10))
                .foregroundColor(colorMuted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0x0F1A15))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(colorBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var lastCheckSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Последняя проверка")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(colorText)

            HStack(spacing: 10) {
                Text("◷")
                    .font(.system(size: 18))
                    .foregroundColor(colorMuted)
                    .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(lastTitle)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(colorText)
                    Text(lastSubtitle)
                        .font(.system(size: 11))
                        .foregroundColor(colorMuted)
                }

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(colorCard)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(colorBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private var reportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Отчёт")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(colorText)

                Spacer()

                Button {
                    UIPasteboard.general.string = report
                } label: {
                    Text("Скопировать отчёт")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(colorAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(colorBorder, lineWidth: 1)
                        )
                }
                .disabled(report.isEmpty)
                .opacity(report.isEmpty ? 0.45 : 1)
            }

            ScrollView {
                Text(report.isEmpty ? "Отчёт появится здесь." : report)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(reportColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(height: 180)
            .background(colorCardDeep)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(colorBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .id("report")
    }

    private var reportColor: Color {
        if report.isEmpty {
            return colorMuted
        }
        switch heroState {
        case .found:
            return colorDanger
        case .error:
            return colorWarn
        case .clean, .ready, .scanning:
            return colorOk
        }
    }

    private var dateLabel: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "dd MMM · HH:mm"
        return formatter.string(from: Date()).uppercased()
    }

    private var elapsedLabel: String {
        formatDuration(elapsed)
    }

    private var speedLabel: String {
        "\(speed) ф/с"
    }

    private var statusLine: String {
        switch heroState {
        case .ready:
            return "Ожидание запуска"
        case .scanning:
            return "Проверено: \(filesScanned) файлов; найдено: 0"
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
            return "Найдено: 2"
        case .error:
            return "Ошибки доступа"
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
            return "Найдены файл и пакет в демо-наборе."
        case .error:
            return "Часть демо-данных недоступна."
        }
    }

    private func formatDuration(_ value: Double) -> String {
        let total = max(0, Int(value))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func startScan() {
        scanTask?.cancel()
        heroState = .scanning
        progress = 0
        filesScanned = 0
        elapsed = 0
        speed = 0
        report = ""

        scanTask = Task { @MainActor in
            for step in 1...20 {
                try? await Task.sleep(nanoseconds: 70_000_000)
                if Task.isCancelled { return }

                progress = Double(step) / 20.0
                elapsed = Double(step) * 0.07
                filesScanned = step * 37
                speed = Int(Double(filesScanned) / max(elapsed, 0.01))
            }

            heroState = .found
            report = sampleReport
        }
    }

    private func handleMenu(_ id: String, proxy: ScrollViewProxy) {
        withAnimation(.easeInOut(duration: 0.2)) {
            showSidebar = false
        }

        switch id {
        case "scan":
            break
        case "results":
            DispatchQueue.main.async {
                withAnimation {
                    proxy.scrollTo("report", anchor: .top)
                }
            }
        case "about":
            alertText = """
            Это iOS-демо интерфейса TRACE. Реальный скан чужих файлов и установленных приложений на iOS запрещён sandbox. Здесь проверка имитируется.
            """
            showAlert = true
        default:
            alertText = "В демо доступны только экран сканера и отчёт."
            showAlert = true
        }
    }
}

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
            return "Совпадений не найдено. Отчёт ниже."
        case .found:
            return "Проверь отчёт ниже: файлы, папки и пакеты."
        case .error:
            return "Совпадений нет, но часть папок недоступна."
        }
    }

    var buttonTitle: String {
        switch self {
        case .scanning: return "Проверка…"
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

private struct MenuItem: Identifiable {
    let id: String
    let icon: String
    let title: String
}

private struct SidebarView: View {
    let onSelect: (String) -> Void

    private let items = [
        MenuItem(id: "scan", icon: "▣", title: "Сканер"),
        MenuItem(id: "results", icon: "▤", title: "Результаты"),
        MenuItem(id: "search", icon: "⌕", title: "Поиск файлов"),
        MenuItem(id: "sha", icon: "▥", title: "База SHA-256"),
        MenuItem(id: "everything", icon: "▸", title: "Everything"),
        MenuItem(id: "history", icon: "◷", title: "История"),
        MenuItem(id: "about", icon: "ⓘ", title: "О сканере"),
        MenuItem(id: "pult", icon: "◉", title: "Пульт"),
        MenuItem(id: "diag", icon: "⚙", title: "Диагностика")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            brand

            Spacer().frame(height: 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(items) { item in
                        Button {
                            onSelect(item.id)
                        } label: {
                            Text("\(item.icon)  \(item.title)")
                                .font(.system(
                                    size: 11.5,
                                    weight: item.id == "scan" ? .semibold : .regular
                                ))
                                .foregroundColor(
                                    item.id == "scan" ? colorAccent : colorMuted
                                )
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 9)
                                .background(
                                    item.id == "scan" ? colorCardAlt : Color.clear
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(
                                            item.id == "scan"
                                                ? Color(hex: 0x7FC77A)
                                                : Color.clear,
                                            lineWidth: 1
                                        )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }

            Spacer()

            Text("●  Демо-режим")
                .font(.system(size: 9))
                .foregroundColor(colorMuted)
                .padding(.horizontal, 8)
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(colorSidebarBg)
        .ignoresSafeArea(edges: .vertical)
    }

    private var brand: some View {
        HStack(spacing: 8) {
            Text("//")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(colorAccentDark)
                .frame(width: 38, height: 38)
                .background(colorAccent)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 1) {
                Text("TRACE")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(colorText)
                    .tracking(1)
                Text("ROBLOX SCANNER")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundColor(colorMuted)
                    .tracking(2)
            }
        }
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
