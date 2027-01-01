import SwiftUI

struct LookStep: View {
    let model: AppModel

    var body: some View {
        PageView(title: "Speak, and it is written") {
            Text(verbatim: "ابعتلي الـ screenshot بتاع صفحة الدفع قبل الاجتماع.")
                .font(.system(size: 20, weight: .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 18)
                .card()
                .environment(\.layoutDirection, .rightToLeft)
            Text(verbatim: model.howToSpeak).font(.system(size: 13)).foregroundStyle(Palette.dim)
            Label("Your voice stays on this Mac.", systemImage: "lock").font(.system(size: 13))
        }
    }
}
