import SwiftUI

/// Your quicklinks and snippets, and the way in from Raycast.
struct LibraryPage: View {
    var body: some View {
        Page(title: "links and snippets", sub: "find them by name in the launcher.") {
            VStack(alignment: .leading, spacing: 0) {
                GroupTitle("quicklinks. put {query} where what you type should go.").padding(.bottom, 8)
                Card {
                    VStack(spacing: 0) {
                        ForEach(Store.shared.prefs.links) { l in
                            row { Field2("name", \.links, l.id, \.name).frame(width: 200); Field2("https://… or ~/folder", \.links, l.id, \.link) } remove: { Store.shared.change { $0.links.removeAll { $0.id == l.id } } }
                        }
                        HStack { Pill("add a quicklink", height: 26) { Store.shared.change { $0.links.append(Quicklink(name: "new link", link: "https://")) } }; Spacer() }.frame(height: 42)
                    }
                    .padding(.horizontal, 14)
                }
                GroupTitle("snippets. {date}, {time} and {clipboard} get filled in.").padding(.top, 20).padding(.bottom, 8)
                Card {
                    VStack(spacing: 0) {
                        ForEach(Store.shared.prefs.snippets) { s in
                            row { Field2("name", \.snippets, s.id, \.name).frame(width: 150); Field2("keyword", \.snippets, s.id, \.keyword).frame(width: 90); Field2("text", \.snippets, s.id, \.text) } remove: { Store.shared.change { $0.snippets.removeAll { $0.id == s.id } } }
                        }
                        HStack { Pill("add a snippet", height: 26) { Store.shared.change { $0.snippets.append(Snippet(name: "new snippet", text: "")) } }; Spacer() }.frame(height: 42)
                    }
                    .padding(.horizontal, 14)
                }
                GroupTitle("coming from raycast?").padding(.top, 20).padding(.bottom, 8)
                Card { RaycastPanel().padding(14) }
            }
        }
    }

    private func row(@ViewBuilder _ fields: () -> some View, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            fields()
            Button { Feedback.tap(); remove() } label: { Icon(.close, 12).foregroundStyle(Theme.dim).frame(width: 26, height: 26).contentShape(.rect) }.buttonStyle(Hover(radius: 7)).accessibilityLabel("remove")
        }
        .frame(height: 40).overlay(alignment: .bottom) { Line() }
    }
}

/// A text box bound to one part of one entry in a list.
private struct Field2<T: Identifiable>: View where T.ID == String {
    let hint: String
    let value: Binding<String>
    init(_ hint: String, _ list: WritableKeyPath<Prefs, [T]>, _ id: String, _ part: WritableKeyPath<T, String>) {
        self.hint = hint
        value = Binding(get: { Store.shared.prefs[keyPath: list].first { $0.id == id }?[keyPath: part] ?? "" },
                        set: { v in Store.shared.change { p in if let i = p[keyPath: list].firstIndex(where: { $0.id == id }) { p[keyPath: list][i][keyPath: part] = v } } })
    }
    var body: some View {
        TextField(hint, text: value).textFieldStyle(.plain).font(.system(size: 12.5)).padding(.horizontal, 7).frame(height: 26).background(Theme.over(0.05), in: .rect(cornerRadius: 6))
    }
}
