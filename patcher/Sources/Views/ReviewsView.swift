// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import SwiftUI

/// Reviews of a product (owner 24.11: «все видят его, и общая сводка в звездах … один аккаунт — один отзыв»).
struct ReviewsSection: View {
    @EnvironmentObject var account: AccountStore
    let product: Product
    @State private var writing = false
    @State private var viewing: PublicUser?
    @State private var deleting: Review?
    @State private var showAll = false
    @State private var replying: Review?
    @State private var top = true
    /// The order is taken when the list loads or the filter changes, not on every vote: a liked row stays where it is.
    @State private var order: [String: Int] = [:]

    private var page: ReviewsPage? { account.reviews[product.id] }
    /// 1.4.22 (server 19.12): the product's author pins, answers and marks reviews on their own product page too.
    private var isAuthor: Bool { account.user != nil && account.user?.uid == product.author.uid }

    private func arranged(_ items: [Review]) -> [Review] {
        guard !order.isEmpty else { return sorted(items) }
        return items.enumerated().sorted { a, b in
            (order[a.element.uid] ?? Int.max, a.offset) < (order[b.element.uid] ?? Int.max, b.offset)
        }.map(\.element)
    }

    private func takeOrder() {
        order = Dictionary(uniqueKeysWithValues: sorted(page?.items ?? []).enumerated().map { ($1.uid, $0) })
    }

    /// «Лучшие» by votes, «Новые» by date; a pinned review stays first in both.
    private func sorted(_ items: [Review]) -> [Review] {
        items.sorted { a, b in
            if (a.pinned ?? false) != (b.pinned ?? false) { return a.pinned ?? false }
            if top {
                let sa = (a.likes ?? 0) - (a.dislikes ?? 0), sb = (b.likes ?? 0) - (b.dislikes ?? 0)
                if sa != sb { return sa > sb }
            }
            return (a.edited ?? a.at) > (b.edited ?? b.at)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T("Отзывы")).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text)
                .padding(.horizontal, 4)
            summaryCard
            mineCard
            let items = arranged((page?.items ?? []).filter { $0.uid != account.user?.uid })
            if items.count > 1 {
                HStack(spacing: 8) {
                    FilterChip(title: T("Лучшие"), on: top) { top = true }
                    FilterChip(title: T("Новые"), on: !top) { top = false }
                }
                .animation(Motion.spatialFast, value: top)
            }
            ForEach(showAll ? items : Array(items.prefix(10))) { r in row(r) }
            if items.count > 10 && !showAll {
                Button(T("Показать все (%@)", String(items.count))) { withAnimation(.spring()) { showAll = true } }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .onAppear(perform: takeOrder)
        .onChange(of: top) { _ in withAnimation(Motion.spatial) { takeOrder() } }
        .onChange(of: (page?.items ?? []).map { "\($0.uid)|\($0.pinned ?? false)" }) { _ in takeOrder() }
        .sheet(isPresented: $writing) {
            ReviewEditor(product: product, existing: account.myReview(product.id)).environmentObject(account)
        }
        .sheet(item: $viewing) { ProfileSheet(user: $0) }
        .sheet(item: $replying) { r in
            OwnerReplySheet(review: r) { text in
                Task { await account.ownerAction(product.id, r, ["reply": text.isEmpty ? NSNull() : text]) }
            }
        }
        .alert(T("Удалить отзыв?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { r in
            Button(T("Отмена"), role: .cancel) {}
            Button(T("Удалить"), role: .destructive) {
                Task { await account.deleteReview(product.id, uid: r.uid == account.user?.uid ? nil : r.uid) }
            }
        } message: { r in Text(T("Отзыв @%@ пропадёт у всех.", r.user.handle)) }
    }

    @ViewBuilder private var summaryCard: some View {
        let s = page?.summary ?? .empty
        if s.count > 0 {
            HStack(alignment: .center, spacing: 18) {
                VStack(spacing: 4) {
                    Text(Format.rating(s.avg)).font(Font2.rounded(44, .bold)).foregroundColor(Palette.text)
                    Stars(value: s.avg, size: 13)
                    Text(T("Оценок: %@", String(s.count))).font(Font2.rounded(12)).foregroundColor(Palette.muted)
                }
                VStack(spacing: 4) {
                    ForEach((1...5).reversed(), id: \.self) { n in
                        HStack(spacing: 6) {
                            Text("\(n)").font(Font2.rounded(11, .semibold)).foregroundColor(Palette.muted).frame(width: 10)
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Palette.surface2)
                                    Capsule().fill(Palette.warning)
                                        .frame(width: g.size.width * CGFloat(s.dist[safe: n - 1] ?? 0) / CGFloat(max(s.count, 1)))
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
                .accessibilityHidden(true)
            }
            .card()
        } else if page != nil {
            Text(T("Отзывов пока нет.")).font(Font2.rounded(14)).foregroundColor(Palette.muted).padding(.horizontal, 4)
        }
    }

    @ViewBuilder private var mineCard: some View {
        if !account.loggedIn {
            VStack(alignment: .leading, spacing: 12) {
                Text(T("Войди, чтобы оценить и написать отзыв.")).font(Font2.rounded(15)).foregroundColor(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                LoginButton()
            }
            .card()
        } else if let mine = account.myReview(product.id) {
            VStack(alignment: .leading, spacing: 8) {
                Text(T("Твой отзыв")).font(Font2.rounded(13, .semibold)).foregroundColor(Palette.muted)
                row(mine, own: true)
            }
        } else {
            Button {
                Haptics.tap()
                writing = true
            } label: { Label(T("Написать отзыв"), systemImage: "square.and.pencil") }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    private func row(_ r: Review, own: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button { viewing = r.user } label: {
                    HStack(spacing: 10) {
                        AvatarView(path: r.user.avatar, size: 40, fallback: r.user.handle)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                NickText(text: r.user.nick, style: r.user.style, size: 15)
                                if let b = r.user.style?.badges, !b.isEmpty { BadgeRow(badges: b, size: 16, limit: 3) }
                            }
                            Text("@\(r.user.handle)").font(Font2.rounded(12)).foregroundColor(Palette.muted).lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
                Spacer(minLength: 4)
                if own {
                    Button { writing = true } label: { Image(systemName: "pencil").frame(width: 44, height: 44) }
                        .foregroundColor(Palette.sky).accessibilityLabel(T("Изменить"))
                }
                if account.isOwner || isAuthor {
                    ownerMenu(r)
                } else if own {
                    Button { deleting = r } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                        .foregroundColor(Palette.danger).accessibilityLabel(T("Удалить"))
                }
            }
            if r.pinned == true {
                Label(T("Закреплён"), systemImage: "pin.fill").font(Font2.rounded(12, .semibold)).foregroundColor(Palette.sky)
            }
            HStack(spacing: 8) {
                Stars(value: Double(r.stars), size: 12)
                if let d = r.date { Text(Format.date(d)).font(Font2.rounded(12)).foregroundColor(Palette.muted) }
                if r.edited != nil { Text(T("изменён")).font(Font2.rounded(12)).foregroundColor(Palette.muted) }
            }
            if !r.text.isEmpty {
                Text(r.text).font(Font2.rounded(15)).foregroundColor(Palette.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if let reply = r.reply {
                VStack(alignment: .leading, spacing: 4) {
                    Text(T("Ответ разработчика")).font(Font2.rounded(12, .semibold)).foregroundColor(Palette.sky)
                    Text(reply.text).font(Font2.rounded(14)).foregroundColor(Palette.text)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Shape3.small, style: .continuous).fill(Palette.surface2))
            }
            HStack(spacing: 8) {
                vote(r, "like", icon: "hand.thumbsup", count: r.likes ?? 0, own: own)
                vote(r, "dislike", icon: "hand.thumbsdown", count: r.dislikes ?? 0, own: own)
                if r.liked == true {
                    Label(product.community == true ? T("Автору понравилось") : T("Небесному понравилось"), systemImage: "heart.fill")
                        .font(Font2.rounded(12, .semibold)).foregroundColor(Palette.danger)
                        .padding(.leading, 4)
                }
                Spacer(minLength: 0)
            }
        }
        .card(padding: 14, fill: r.pinned == true ? Palette.container : Palette.surface)
    }

    /// 1.4.1: like / dislike; the selected one is filled. Your own review shows the counts only.
    private func vote(_ r: Review, _ v: String, icon: String, count: Int, own: Bool) -> some View {
        VoteButton(on: r.mine == v, icon: icon, count: count, like: v == "like") {
            Task { await account.react(product.id, r, v) }
        }
        .disabled(own || account.user == nil)
    }

    private func ownerMenu(_ r: Review) -> some View {
        Menu {
            Button { Task { await account.ownerAction(product.id, r, ["pin": !(r.pinned ?? false)]) } } label: {
                Label(r.pinned == true ? T("Открепить") : T("Закрепить"), systemImage: r.pinned == true ? "pin.slash" : "pin")
            }
            Button { replying = r } label: { Label(r.reply == nil ? T("Ответить") : T("Изменить ответ"), systemImage: "arrowshape.turn.up.left") }
            if account.isOwner || r.uid == account.user?.uid {
                Button(role: .destructive) { deleting = r } label: { Label(T("Удалить"), systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 20, weight: .semibold)).foregroundColor(Palette.sky)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(account.isOwner ? T("Действия владельца") : T("Действия автора"))
    }
}

/// 1.4.22 (owner 18.12: «анимация лайка комментария»): a ripple from the finger, the icon grows a little and settles
/// back, the fill comes in smoothly, the counter rolls with it. The row keeps its height (the button's is fixed).
struct VoteButton: View {
    let on: Bool
    let icon: String
    let count: Int
    let like: Bool
    let action: () -> Void
    @State private var bump = false

    var body: some View {
        Button {
            action()
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { bump = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { bump = false }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: on ? icon + ".fill" : icon).font(.system(size: 14, weight: .semibold))
                    .scaleEffect(bump ? 1.3 : 1)
                    .rotationEffect(.degrees(bump ? (like ? -12 : 12) : 0))
                if count > 0 { Counter(value: count).transition(.opacity.combined(with: .scale(scale: 0.6))) }
            }
            .foregroundColor(on ? Palette.onSky : Palette.text)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: on ? 18 : 12, style: .continuous).fill(on ? Palette.sky : Palette.surface2))
            .ripple(RoundedRectangle(cornerRadius: on ? 18 : 12, style: .continuous), color: on ? Palette.onSky : Palette.text)
            .clipShape(RoundedRectangle(cornerRadius: on ? 18 : 12, style: .continuous))   // the rolling number stays inside
            .animation(Motion.effects, value: on)
            .animation(Motion.spatialFast, value: count)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(height: 44)
        .accessibilityLabel(like ? T("Нравится, %@", String(count)) : T("Не нравится, %@", String(count)))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A number that slides to its new value: up when it grows, down when it falls.
struct Counter: View {
    let value: Int
    @State private var last: Int?

    var body: some View {
        let up = value >= (last ?? value)
        Text("\(value)").font(Font2.rounded(13, .semibold)).monospacedDigit()
            .id(value)
            .transition(.asymmetric(insertion: .move(edge: up ? .bottom : .top).combined(with: .opacity),
                                    removal: .move(edge: up ? .top : .bottom).combined(with: .opacity)))
            .onChange(of: value) { [value] _ in last = value }
    }
}

/// M3 filter chip: outlined, tonal with a check mark when on.
struct FilterChip: View {
    let title: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button {
            guard !on else { return }
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).transition(.scale.combined(with: .opacity)) }
                Text(title).font(Font2.rounded(14, .semibold))
            }
            .foregroundColor(on ? Palette.onSky : Palette.text)
            .padding(.horizontal, 14).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Palette.sky : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Color.clear : Palette.muted.opacity(0.55), lineWidth: 1))
            .ripple(cornerRadius: 9, color: on ? Palette.onSky : Palette.text)
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 1.4.1: the owner's answer under a review (empty text removes it).
struct OwnerReplySheet: View {
    @Environment(\.dismiss) private var dismiss
    let review: Review
    let send: (String) -> Void
    @State private var text = ""

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(T("Ответ @%@", review.user.handle)).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundColor(Palette.muted).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(T("Закрыть"))
                }
                .padding(.top, 16)
                TextEditor(text: $text)
                    .font(Font2.rounded(16)).foregroundColor(Palette.text)
                    .frame(minHeight: 140)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: Shape3.medium, style: .continuous).fill(Palette.surface))
                    .accessibilityLabel(T("Текст ответа"))
                Button(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? T("Убрать ответ") : T("Ответить")) {
                    send(text.trimmingCharacters(in: .whitespacesAndNewlines))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                Spacer()
            }
            .padding(.horizontal, 16)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            UITextView.appearance().backgroundColor = .clear
            text = review.reply?.text ?? ""
        }
    }
}

struct ReviewEditor: View {
    @EnvironmentObject var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    let product: Product
    let existing: Review?
    @State private var stars = 0
    @State private var text = ""
    @State private var sending = false

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(existing == nil ? T("Отзыв о %@", product.name) : T("Изменить отзыв"))
                        .font(Font2.rounded(22, .bold)).foregroundColor(Palette.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundColor(Palette.muted)
                    }
                    .accessibilityLabel(T("Закрыть"))
                }
                .padding(.top, 20)
                HStack(spacing: 6) {
                    ForEach(1...5, id: \.self) { i in
                        Button {
                            Haptics.selection()
                            stars = i
                        } label: {
                            Image(systemName: i <= stars ? "star.fill" : "star")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundColor(i <= stars ? Palette.warning : Palette.muted)
                                .frame(width: 48, height: 48)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(T("%@ из 5", String(i)))
                        .accessibilityAddTraits(i == stars ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity)
                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(T("Что понравилось, что нет")).font(Font2.rounded(15)).foregroundColor(Palette.muted)
                            .padding(.horizontal, 13).padding(.vertical, 16)
                    }
                    TextEditor(text: $text)
                        .font(Font2.rounded(15)).foregroundColor(Palette.text)
                        .frame(minHeight: 160)
                        .padding(8)
                        .onChange(of: text) { t in if t.count > 1000 { text = String(t.prefix(1000)) } }
                }
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.surface2))
                Text("\(text.count) / 1000").font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Button {
                    sending = true
                    Task {
                        if await account.sendReview(product.id, stars: stars, text: text) { dismiss() }
                        sending = false
                    }
                } label: {
                    HStack(spacing: 8) {
                        if sending { ProgressView().tint(Palette.onSky) }
                        Text(T("Отправить"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle(enabled: stars > 0 && !sending))
                .disabled(stars == 0 || sending)
                if let e = account.error {
                    Text(e).font(Font2.rounded(13)).foregroundColor(Palette.danger)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            UITextView.appearance().backgroundColor = .clear
            account.error = nil
            if let existing { stars = existing.stars; text = existing.text }
        }
    }
}

/// 1.4.3: the sign-in code, for when SkyTok asks for it (the confirmation came from another network).
struct LoginPinNote: View {
    @EnvironmentObject var account: AccountStore

    var body: some View {
        if account.loggingIn, let pin = account.loginPin, pin.count == 6 {
            if account.manualLogin {
                // 1.4.7: SkyTok did not open from here: the code is typed in SkyTok by hand
                VStack(alignment: .leading, spacing: 6) {
                    Text(T("SkyTok не открылся отсюда. Открой его сам, выбери «Войти по коду» и введи:"))
                        .font(Font2.rounded(14)).foregroundColor(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    Text(pin.prefix(3) + " " + pin.suffix(3)).font(Font2.rounded(30, .bold)).monospacedDigit().foregroundColor(Palette.text)
                        .textSelection(.enabled)
                        .accessibilityLabel(T("Код: %@", pin.map(String.init).joined(separator: " ")))
                    Text(T("Код действует 10 минут. Вход завершится здесь сам."))
                        .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(T("Если SkyTok спросит код:")).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                        Text(pin.prefix(3) + " " + pin.suffix(3)).font(Font2.rounded(15, .semibold)).monospacedDigit().foregroundColor(Palette.text)
                            .textSelection(.enabled)
                    }
                    Button(T("SkyTok не открылся?")) { account.manualLogin = true }
                        .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
                        .frame(minHeight: 44)
                }
            }
        }
    }
}

/// «Войти через TikTok»: opens SkyTok, which asks whether to sign in to the patcher with its account.
struct LoginButton: View {
    @EnvironmentObject var account: AccountStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if account.loggingIn {
                HStack(spacing: 10) {
                    ProgressView().tint(Palette.sky)
                    Text(T("Подтверди вход в SkyTok")).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                    Spacer()
                    Button(T("Отмена")) { account.cancelLogin() }.buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
                }
                LoginPinNote()
            } else {
                Button {
                    Haptics.tap()
                    Task { await account.login() }
                } label: { Label(T("Войти через TikTok"), systemImage: "person.crop.circle.badge.checkmark") }
                .buttonStyle(PrimaryButtonStyle())
            }
            if let e = account.error {
                Text(e).font(Font2.rounded(13)).foregroundColor(Palette.warning).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
