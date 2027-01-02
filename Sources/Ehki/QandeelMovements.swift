extension QandeelMovement {
    static let all = [waiting, hearing, writing, happy, unsure, travelling]

    static let waiting = QandeelMovement(length: 4, tracks: [
        .tilt: [.init(0, 0), .init(0.8, 0.05), .init(2.1, 0.5, .start), .init(2.3, 0.54), .init(2.46, -0.2, .end), .init(2.75, 0.04),
            .init(3.05, -0.22), .init(3.25, -0.22), .init(3.5, 0.16), .init(3.68, 0.16), .init(4, 0)],
        .down: [.init(0, 0), .init(0.8, 0.02), .init(2.1, 0.3, .start), .init(2.3, 0.33), .init(2.46, -0.24, .end), .init(2.8, 0.05),
            .init(3.1, 0), .init(4, 0)],
        .squash: [.init(0, 0), .init(2.1, 0.4), .init(2.3, 0.45), .init(2.44, -0.7, .end), .init(2.7, 0.35), .init(3, 0), .init(4, 0)],
        .fan: [.init(0, 0), .init(1.8, -0.15), .init(2.3, -0.15), .init(2.48, 1, .end), .init(3, 0), .init(4, 0)],
        .leftArm: [.init(0, 0), .init(2.3, 0), .init(2.5, 0.75, .end), .init(2.95, 0), .init(4, 0)],
        .rightArm: [.init(0, 0), .init(2.3, 0), .init(2.5, 0.75, .end), .init(2.95, 0), .init(4, 0)],
    ])

    static let hearing = QandeelMovement(length: 3, tracks: [
        .across: [.init(0, 0), .init(0.4, 0.22, .end), .init(2.45, 0.22), .init(3, 0)],
        .tilt: [.init(0, 0), .init(0.15, -0.08), .init(0.42, 0.42, .end), .init(0.9, 0.34), .init(1.2, 0.44), .init(1.5, 0.34), .init(1.8, 0.44),
            .init(2.1, 0.36), .init(2.4, 0.4), .init(2.9, 0), .init(3, 0)],
        .down: [.init(0, 0), .init(0.15, 0.06), .init(0.36, -0.2, .end), .init(2.4, -0.12), .init(2.9, 0), .init(3, 0)],
        .squash: [.init(0, 0), .init(0.15, 0.3), .init(0.36, -0.55, .end), .init(0.7, -0.1), .init(0.86, 0.38), .init(1.05, -0.15),
            .init(1.2, 0.3), .init(1.38, -0.2), .init(1.56, 0.42), .init(1.8, -0.1), .init(1.95, 0.3), .init(2.2, -0.1), .init(2.6, 0.1),
            .init(3, 0)],
        .rightArm: [.init(0, 0), .init(0.15, 0), .init(0.5, 1.5, .end), .init(2.35, 1.5), .init(2.8, 0), .init(3, 0)],
        .fan: [.init(0, 0), .init(0.4, 0.35), .init(2.3, 0.2), .init(2.9, 0), .init(3, 0)],
    ])

    static let writing = QandeelMovement(length: 4, tracks: [
        .puff: [.init(0, 0), .init(0.3, 0), .init(0.42, 0.11, .end), .init(0.58, 0.09), .init(0.7, 0.2, .end), .init(0.86, 0.18),
            .init(0.98, 0.31, .end), .init(1.4, 0.34), .init(1.56, -0.05, .end), .init(1.9, 0), .init(4, 0)],
        .squash: [.init(0, 0), .init(0.3, -0.2), .init(0.42, 0.2), .init(0.7, 0.12), .init(0.98, 0.2), .init(1.4, 0.05), .init(1.56, 0.85, .end),
            .init(1.95, -0.3), .init(2.25, 0.12), .init(2.5, 0), .init(2.86, 0.25), .init(2.96, -0.65, .end), .init(3.2, 0.2), .init(3.45, 0),
            .init(4, 0)],
        .down: [.init(0, 0), .init(1.1, -0.08), .init(1.4, -0.16), .init(1.56, 0.12, .end), .init(2, -0.06), .init(2.4, 0), .init(2.86, 0.05),
            .init(2.96, -0.26, .end), .init(3.2, 0.04), .init(3.5, 0), .init(4, 0)],
        .tilt: [.init(0, 0), .init(0.3, 0.16), .init(1, 0.05), .init(1.5, 0), .init(2.1, 0), .init(2.5, -0.2), .init(2.84, -0.2),
            .init(2.96, 0.1, .end), .init(3.3, -0.16), .init(3.6, -0.16), .init(4, 0)],
        .stretch: [.init(0, 0), .init(1, 0), .init(1.5, -0.32), .init(3.5, -0.32), .init(4, 0)],
        .shiver: [.init(0, 0), .init(1, 0), .init(1.15, 1), .init(1.42, 1), .init(1.5, 0), .init(4, 0)],
        .fan: [.init(0, 0), .init(1, -0.3), .init(1.4, -0.35), .init(1.58, 0.5, .end), .init(2.1, 0), .init(2.86, 0), .init(2.98, 0.6, .end),
            .init(3.3, 0), .init(4, 0)],
        .leftArm: [.init(0, 0), .init(2.9, 0), .init(3.05, 0.5, .end), .init(3.4, 0), .init(4, 0)],
        .rightArm: [.init(0, 0), .init(2.9, 0), .init(3.05, 0.5, .end), .init(3.4, 0), .init(4, 0)],
    ])

    static let happy = QandeelMovement(length: 3.5, tracks: [
        .stretch: [.init(0, 0), .init(0.2, -0.2), .init(1.7, -0.1), .init(1.9, -0.2), .init(3.2, -0.2), .init(3.5, 0)],
        .down: [.init(0, 0), .init(0.3, 0.2), .init(0.68, -0.95, .end), .init(1.05, 0.14, .start), .init(1.18, 0.16), .init(1.42, -0.38, .end),
            .init(1.68, 0.1, .start), .init(1.9, 0), .init(3.5, 0)],
        .squash: [.init(0, 0), .init(0.3, 0.8), .init(0.5, -0.7, .end), .init(0.8, -0.15), .init(1.02, -0.45), .init(1.14, 0.9, .end),
            .init(1.36, -0.45), .init(1.66, -0.2), .init(1.76, 0.6, .end), .init(2, -0.1), .init(2.2, 0.2), .init(2.4, -0.05), .init(2.6, 0.2),
            .init(2.9, 0), .init(3.5, 0)],
        .spin: [.init(0, 0), .init(0.34, 0), .init(1.35, 6.2832), .init(3.5, 6.2832)],
        .flare: [.init(0, 0), .init(0.4, 0), .init(0.72, 1), .init(1.1, 0.5), .init(1.5, 0), .init(3.5, 0)],
        .fan: [.init(0, 0), .init(0.4, -0.2), .init(0.72, 1.2), .init(1.15, 0.7), .init(1.45, 0.9), .init(1.9, 0.1), .init(3.5, 0)],
        .leftArm: [.init(0, 0), .init(0.3, 0), .init(0.62, 1.4, .end), .init(1.1, 1), .init(1.45, 1.5), .init(2.7, 1.5), .init(3.2, 0),
            .init(3.5, 0)],
        .rightArm: [.init(0, 0), .init(0.3, 0), .init(0.62, 1.4, .end), .init(1.1, 1), .init(1.45, 1.5), .init(2.7, 1.5), .init(3.2, 0),
            .init(3.5, 0)],
        .tilt: [.init(0, 0), .init(1.7, 0), .init(1.92, 0.26), .init(2.14, -0.26), .init(2.36, 0.26), .init(2.58, -0.22), .init(2.85, 0.06),
            .init(3.1, 0), .init(3.5, 0)],
        .across: [.init(0, 0), .init(1.7, 0), .init(1.92, 0.1), .init(2.14, -0.1), .init(2.36, 0.1), .init(2.58, -0.08), .init(2.9, 0),
            .init(3.5, 0)],
    ])

    static let unsure = QandeelMovement(length: 2.5, tracks: [
        .tilt: [.init(0, 0), .init(0.24, 0, .end), .init(0.55, -0.36), .init(0.8, -0.36), .init(1.08, 0.32), .init(1.28, 0.32), .init(1.55, 0.1),
            .init(2.0, 0.1), .init(2.4, 0), .init(2.5, 0)],
        .across: [.init(0, 0), .init(0.3, 0, .end), .init(2.5, 0)],
        .down: [.init(0, 0), .init(0.24, -0.22, .end), .init(0.5, 0), .init(1.3, 0), .init(1.55, 0.2, .end), .init(2.0, 0.2), .init(2.4, 0),
            .init(2.5, 0)],
        .squash: [.init(0, 0), .init(0.24, -0.75, .end), .init(0.5, 0.15), .init(1.3, 0), .init(1.55, 0.5, .end), .init(2.0, 0.45), .init(2.4, 0),
            .init(2.5, 0)],
        .rightArm: [.init(0, 0), .init(0.3, 0.3, .end), .init(0.6, 0), .init(1.3, 0), .init(1.58, 1.05, .end), .init(1.98, 1.05), .init(2.3, 0),
            .init(2.5, 0)],
        .leftArm: [.init(0, 0), .init(0.28, 0.5, .end), .init(0.6, 0), .init(1.3, 0), .init(1.58, 1.05, .end), .init(1.98, 1.05), .init(2.3, 0),
            .init(2.5, 0)],
        .fan: [.init(0, 0), .init(0.26, 1, .end), .init(0.65, 0), .init(1.3, 0), .init(1.6, 0.5), .init(2.0, 0.5), .init(2.4, 0), .init(2.5, 0)],
    ])

    static let travelling = QandeelMovement(length: 4, tracks: [
        .trip: [.init(0, 0), .init(0.3, -0.07), .init(0.78, 1.05, .sharp), .init(1.02, 1), .init(2, 1), .init(2.3, 1.07),
            .init(2.78, -0.05, .sharp), .init(3.02, 0), .init(4, 0)],
        .tilt: [.init(0, 0), .init(0.3, 0.4), .init(0.5, -1.05, .end), .init(0.68, -1.05), .init(0.9, 0.42, .end), .init(1.15, -0.1),
            .init(1.35, 0), .init(2, 0), .init(2.3, -0.4), .init(2.5, 1.05, .end), .init(2.68, 1.05), .init(2.9, -0.42, .end), .init(3.15, 0.1),
            .init(3.35, 0), .init(4, 0)],
        .squash: [.init(0, 0), .init(0.3, 0.65), .init(0.5, -0.9), .init(0.7, -0.8), .init(0.9, 0.6, .end), .init(1.15, -0.15), .init(1.35, 0),
            .init(2, 0), .init(2.3, 0.65), .init(2.5, -0.9), .init(2.7, -0.8), .init(2.9, 0.6, .end), .init(3.15, -0.15), .init(3.35, 0),
            .init(4, 0)],
        .down: [.init(0, 0), .init(0.3, 0.12), .init(0.55, -0.35), .init(0.85, 0.05), .init(1.1, 0), .init(2, 0), .init(2.3, 0.12),
            .init(2.55, -0.35), .init(2.85, 0.05), .init(3.1, 0), .init(4, 0)],
        .fan: [.init(0, 0), .init(0.7, -0.2), .init(0.95, 0.9, .end), .init(1.3, 0), .init(2.7, -0.2), .init(2.95, 0.9, .end), .init(3.3, 0),
            .init(4, 0)],
        .leftArm: [.init(0, 0), .init(1, 0), .init(1.24, 1.5), .init(1.4, 1.1), .init(1.55, 1.5), .init(1.7, 1.1), .init(1.95, 0), .init(4, 0)],
        .rightArm: [.init(0, 0), .init(3, 0), .init(3.24, 1.5), .init(3.4, 1.1), .init(3.55, 1.5), .init(3.7, 1.1), .init(3.95, 0), .init(4, 0)],
    ])
}
