import MidgarKit
import UIKit

/// The media module as an app would stand it up, with a maker that draws its pictures itself: `MIDGAR_DEMO_SHELL=media`.
///
/// `MIDGAR_MEDIA_SCENE` opens it at one place for a capture: `rest`, `framed`, `working`, `done`, `failed`, `options` or
/// `region`. `MIDGAR_MEDIA_PACE` is how many seconds a picture takes, 6 as it comes, and `MIDGAR_MEDIA_LOOP=1` asks for one
/// after another, for a frame count.
final class MediaDemoViewController: UIViewController {
    private let column = MediaStageColumn()
    private lazy var studio = MediaStudioView(look: MediaStageLook(), furniture: column)
    private lazy var runner = MediaRunner { [weak self] job in self?.make(job) ?? AsyncThrowingStream { $0.finish() } }
    private let press = UIButton(configuration: .filled())
    private let more = UIButton(configuration: .gray())
    private let bar = UIStackView()
    private var recipe = MediaRecipe(model: "standard")
    private var pictures: [String: UIImage] = [:]
    private var words: [String: String] = [:]
    private var sketches: [String: UIImage] = [:]
    private var order: [String] = []
    private var shown: String?
    private var arrived: String?
    private var ticks: Timer?
    private var asked = 0

    private static let environment = ProcessInfo.processInfo.environment
    private static let pace = environment["MIDGAR_MEDIA_PACE"].flatMap(Double.init) ?? 6
    private static let prompts = [
        "A lighthouse on a cliff in a storm, painted in thick oil", "The same street in winter, at dusk, with snow on the tram wires",
        "A paper boat crossing a puddle", "My grandmother's kitchen as a film still from 1974",
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        MediaStageView.prewarm()
        view.addSubview(studio)
        press.configuration?.title = "Make"
        press.addAction(UIAction { [weak self] _ in self?.ask() }, for: .primaryActionTriggered)
        more.configuration?.title = "More"
        more.addAction(UIAction { [weak self] _ in self?.openOptions() }, for: .primaryActionTriggered)
        let paint = UIButton(configuration: .gray(), primaryAction: UIAction(title: "Paint") { [weak self] _ in self?.openRegion() })
        let fail = UIButton(configuration: .gray(), primaryAction: UIAction(title: "Fail") { [weak self] _ in self?.ask("fail") })
        bar.spacing = 10
        bar.distribution = .fillEqually
        [press, more, paint, fail].forEach(bar.addArrangedSubview)
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        let wide = bar.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -32)
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([
            wide, bar.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            bar.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            bar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            bar.heightAnchor.constraint(greaterThanOrEqualToConstant: 48),
        ])
        wire()
        refresh()
    }

    private func wire() {
        runner.onChange = { [weak self] change in self?.follow(change) }
        column.onRemedy = { [weak self] _ in
            guard let self, let shown = self.shown else { return }
            self.runner.retry(shown)
        }
        studio.shelf.onPick = { [weak self] id in self?.stand(id) }
        studio.shelf.onStop = { [weak self] id in self?.runner.stop(id) }
        studio.shelf.picture = { [weak self] id, done in done(self?.pictures[id]?.preparingThumbnail(of: CGSize(width: 192, height: 192))) }
        studio.stage.canStep = { [weak self] step in self?.neighbour(step) != nil }
        studio.stage.onStep = { [weak self] step in self?.neighbour(step).map { self?.stand($0) } }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        studio.frame = view.bounds
        studio.covered = UIEdgeInsets(
            top: view.safeAreaInsets.top, left: view.safeAreaInsets.left,
            bottom: view.bounds.height - bar.frame.minY + 10, right: view.safeAreaInsets.right)
    }

    private var hasOpened = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasOpened else { return }
        hasOpened = true
        switch Self.environment["MIDGAR_MEDIA_SCENE"] {
        case "working": ask()
        case "failed": ask("fail")
        case "done":
            for index in 0..<4 { keep(Self.painting(index, ratio: [1, 1.5, 0.66, 1][index]), words: Self.prompts[index]) }
            stand(order.first)
        case "options": openOptions()
        case "region": openRegion()
        default: break
        }
        if Self.environment["MIDGAR_MEDIA_LOOP"] == "1" { ask() }
    }

    private func ask(_ flaw: String? = nil) {
        let words = flaw ?? Self.prompts[asked % Self.prompts.count]
        asked += 1
        let job = MediaJob(words: words, recipe: recipe, ratio: recipe.ratio(in: Self.models[0]) ?? 1)
        guard runner.ask(job) else { return }
        shown = shown.flatMap { runner.queue[$0]?.isOver == false ? $0 : nil } ?? job.id
        refresh()
    }

    private func make(_ job: MediaJob) -> AsyncThrowingStream<MediaMaking, any Error> {
        let index = asked
        return AsyncThrowingStream { continuation in
            let task = Task { [weak self] in
                try await Task.sleep(for: .seconds(Self.pace * 0.4))
                if job.words == "fail" { throw MediaRefusal("The model could not make this one. You were not charged.") }
                let picture = Self.painting(index, ratio: job.ratio)
                for step in 0..<3 {
                    guard let bytes = Self.sketch(picture, step: step) else { continue }
                    continuation.yield(.sketch(bytes, index: step, of: 3))
                    try await Task.sleep(for: .seconds(Self.pace * 0.2))
                }
                let id = job.id + "#0"
                self?.pictures[id] = picture
                self?.words[id] = job.words
                continuation.yield(.made([id]))
                continuation.finish()
            }
            continuation.onTermination = { reason in if case .cancelled = reason { task.cancel() } }
            Task { do { try await task.value } catch { continuation.finish(throwing: error) } }
        }
    }

    private func follow(_ change: MediaRunner.Change) {
        switch change {
        case .started(let job): if runner.queue[shown ?? ""]?.isOver != false { shown = job.id }
        case .sketched(let job, let bytes): sketches[job.id] = UIImage(data: bytes)
        case .finished(let job):
            order.insert(contentsOf: job.results, at: 0)
            if shown == job.id { (shown, arrived) = (job.results.first, job.id) }
            sketches[job.id] = nil
            runner.putAway(job.id)
            if Self.environment["MIDGAR_MEDIA_LOOP"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.ask() }
            }
        case .queued, .failed, .stopped: break
        }
        refresh()
    }

    private func keep(_ picture: UIImage, words said: String) {
        let id = UUID().uuidString
        pictures[id] = picture
        words[id] = said
        order.append(id)
    }

    private func neighbour(_ step: Int) -> String? {
        let all = items.map(\.id)
        guard let place = all.firstIndex(of: shown ?? ""), all.indices.contains(place + step) else { return nil }
        return all[place + step]
    }

    private func stand(_ id: String?) {
        (shown, arrived) = (id, nil)
        refresh()
    }

    private var items: [MediaShelfItem] {
        runner.queue.jobs.reversed().map(MediaShelfItem.init(job:))
            + order.map { MediaShelfItem(id: $0, state: .done, words: words[$0] ?? "") }
    }

    private func refresh() {
        studio.show(state, shelf: items, picked: shown)
        let isWorking = !runner.queue.working.isEmpty
        if isWorking == (ticks == nil) {
            ticks?.invalidate()
            ticks = isWorking ? .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            } : nil
        }
    }

    private var state: MediaStageState {
        guard let shown else {
            var state = MediaStageState()
            state.emptyTitle = "What do you want to see?"
            state.emptyBody = "Describe it, or start from a photo."
            state.isFramed = Self.environment["MIDGAR_MEDIA_SCENE"] == "framed"
            state.ratio = 1.25
            return state
        }
        if let job = runner.queue[shown] {
            if case .failed(let reason, _) = job.state {
                var state = MediaStageState(face: .failed)
                state.sentence = reason
                state.remedies = ["Try Again"]
                state.subject = shown
                return state
            }
            if case .stopped = job.state { return MediaStageState(face: .stopped) }
            return MediaStageState(
                job: job, sketch: sketches[shown], others: runner.queue.open.count - 1, note: "You can leave. It is kept in your gallery.")
        }
        var state = MediaStageState(face: .finished)
        state.picture = pictures[shown]
        state.subject = shown
        state.arrival = arrived
        state.caption = words[shown]
        state.facts = "Standard, 1 edit"
        state.ratio = pictures[shown].map { $0.size.height / $0.size.width } ?? 1
        state.isOpenable = true
        return state
    }

    private func openOptions() {
        let sheet = MediaOptionsViewController(
            models: Self.models, recipe: recipe, hasReference: true, look: MediaStageLook(),
            price: { $0 == 1 ? "1 edit" : "\($0) edits" })
        sheet.onChange = { [weak self] recipe in self?.recipe = recipe }
        sheet.onRegion = { [weak self] in self?.openRegion() }
        present(sheet.inSheet(from: more), animated: true)
    }

    private func openRegion() {
        let picture = shown.flatMap { pictures[$0] } ?? Self.painting(1, ratio: 1.3)
        guard let editor = MediaRegionViewController(picture: picture, look: MediaStageLook()) else { return }
        editor.onDone = { region in
            let mask = region.mask(width: Int(picture.size.width), height: Int(picture.size.height))
            MidgarLog.info("Region: \(mask?.region.count ?? 0) and \(mask?.cutout.count ?? 0) bytes", category: .ui)
        }
        present(editor.inNavigation(), animated: true)
    }
}

/// A maker's props: two models and pictures drawn from nothing.
extension MediaDemoViewController {
    static let models: [MediaModel] = {
        guard let url = Bundle.main.url(forResource: "media-models", withExtension: "json"), let data = try? Data(contentsOf: url),
            let catalog = try? JSONDecoder().decode(MediaCatalog.self, from: data)
        else { return [] }
        return catalog.models
    }()

    /// Hills under a sky, another one for every number.
    nonisolated static func painting(_ seed: Int, ratio: Double) -> UIImage {
        let size = CGSize(width: 1024, height: (1024 * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let hue = CGFloat((seed * 67 + 18) % 360) / 360
            let sky = [UIColor(hue: hue, saturation: 0.55, brightness: 0.95, alpha: 1), UIColor(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.75, brightness: 0.45, alpha: 1)]
            if let fall = CGGradient(colorsSpace: nil, colors: sky.map(\.cgColor) as CFArray, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(fall, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            UIColor(white: 1, alpha: 0.9).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: size.width * 0.62, y: size.height * 0.16, width: 150, height: 150))
            for layer in 0..<4 {
                let path = UIBezierPath()
                let base = size.height * (0.5 + 0.13 * CGFloat(layer))
                path.move(to: CGPoint(x: 0, y: size.height))
                for x in stride(from: CGFloat(0), through: size.width, by: 8) {
                    let wave = sin(x / 130 + CGFloat(seed * 3 + layer * 2)) * 60 + sin(x / 47 + CGFloat(layer)) * 18
                    path.addLine(to: CGPoint(x: x, y: base + wave))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                UIColor(hue: hue, saturation: 0.6, brightness: 0.42 - 0.09 * CGFloat(layer), alpha: 1).setFill()
                path.fill()
            }
        }
    }

    /// The picture as it might have looked on the way: small and coarse, and less so each time.
    nonisolated static func sketch(_ picture: UIImage, step: Int) -> Data? {
        let side = [24.0, 64, 220][min(step, 2)]
        let small = picture.preparingThumbnail(of: CGSize(width: side, height: side * picture.size.height / picture.size.width))
        guard let small else { return nil }
        return UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512 * picture.size.height / picture.size.width)).image { context in
            context.cgContext.interpolationQuality = .high
            small.draw(in: context.format.bounds)
        }.jpegData(compressionQuality: 0.8)
    }
}
