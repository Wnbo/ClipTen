import AppKit
import ClipTenCore
import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var copyFeedback: CopyFeedback
    @ObservedObject var navigation: HistoryNavigation
    let openSettings: () -> Void
    let preview: (ClipRecord) -> Void
    let layoutDidChange: () -> Void
    let select: (ClipRecord) -> Void
    @State private var timestampReference = Date()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "doc.on.clipboard").font(.title2).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("拾贴").font(.headline)
                    Text(store.history.records.isEmpty ? "剪贴板历史" : "ClipTen · 最近 \(store.history.records.count)/10 条")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: openSettings) {
                    Image(systemName: "gearshape").font(.system(size: 16))
                }.buttonStyle(HoverButtonStyle()).help("设置").accessibilityLabel("设置")
            }.padding(16)
            Divider()

            if let permissionNotice = store.permissionNotice {
                Text(permissionNotice).font(.caption).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            if let notice = store.notice {
                Text(notice).font(.caption).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            if let error = store.diskError {
                Button("本地历史异常，点击查看设置") { openSettings() }
                    .font(.caption).foregroundStyle(.red).buttonStyle(.plain).padding(8)
                    .help(error)
                    .interactiveCursor()
            }
            if store.history.records.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "tray")
                        .font(.system(size: 21, weight: .regular))
                        .foregroundStyle(Color.secondary.opacity(0.65))
                        .frame(width: 42, height: 42)
                        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.isLoading ? "正在读取历史…" : "暂无复制记录")
                            .font(.system(size: 13, weight: .medium))
                        Text(store.isLoading ? "已保存的记录即将显示" : "复制文字或图片，即可在这里找回。")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
            } else {
                historyList
            }

            Divider()
            HStack {
                if store.history.records.isEmpty {
                    Text(store.savesToDisk ? "已开启本地保存" : "仅保存在内存中")
                        .font(.system(size: 10)).foregroundStyle(.tertiary)
                } else {
                    Text(navigation.keyboardID == nil ? "点击恢复，再按 ⌘V 粘贴" : "↑↓ 选择   ↩ 复制   Esc 关闭")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !store.history.records.isEmpty {
                    Button("清空") { copyFeedback.cancel(); store.requestClear() }.disabled(store.isLoading)
                        .buttonStyle(HoverButtonStyle(tint: .red))
                        .help("清空未锁定记录和系统剪贴板，保留锁定记录")
                }
                Button("退出") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(HoverButtonStyle())
            }.font(.caption).padding(12)
            if !store.history.records.isEmpty {
                Text(store.savesToDisk ? "已开启本地保存 · 重启后恢复" : "仅保存在内存中 · 退出后清空")
                    .font(.system(size: 10)).foregroundStyle(.tertiary).padding(.bottom, 10)
            }
        }.frame(width: 360)
        .frame(maxHeight: .infinity, alignment: .top)
        .disabled(store.pendingDeletion != nil)
        .overlay {
            if let deletion = store.pendingDeletion {
                ZStack {
                    Color.black.opacity(0.12).contentShape(Rectangle())
                    VStack(alignment: .leading, spacing: 10) {
                        Text(deletionTitle(deletion)).font(.system(size: 13, weight: .semibold))
                        Text(deletionMessage(deletion))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Spacer()
                            Button("取消") { store.cancelDeletion() }
                                .keyboardShortcut(.cancelAction)
                                .buttonStyle(HoverButtonStyle())
                            Button("确认清空") { store.confirmDeletion() }
                                .buttonStyle(HoverButtonStyle(tint: .red))
                        }.font(.system(size: 12))
                    }
                    .padding(16).frame(width: 288)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.secondary.opacity(0.2)))
                    .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                }
            }
        }
        .onAppear { timestampReference = Date() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            timestampReference = Date()
        }
        .onChange(of: store.history.records.count) { _ in layoutDidChange() }
        .onChange(of: store.history.records.map(\.id)) { navigation.updateRecords($0) }
        .onChange(of: store.notice != nil) { _ in layoutDidChange() }
        .onChange(of: store.permissionNotice != nil) { _ in layoutDidChange() }
        .onChange(of: store.diskError != nil) { _ in layoutDidChange() }
    }

    private var historyList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(store.history.records) { record in
                        ClipRow(record: record, thumbnail: store.thumbnail(for: record),
                                timestampReference: timestampReference,
                                isCurrent: store.currentRecordID == record.id,
                                isCopied: copyFeedback.recordID == record.id,
                                isSelected: navigation.keyboardID == record.id,
                                hovering: navigation.highlight == .mouse(record.id),
                                hover: { inside in
                                    guard store.pendingDeletion == nil else { return }
                                    navigation.hover(record.id, inside: inside, pointer: NSEvent.mouseLocation)
                                },
                                canToggleLock: !store.isLoading && !store.isChangingStorage &&
                                    (record.isLocked || store.history.lockedCount < ClipHistory.lockLimit),
                                toggleLock: { copyFeedback.cancel(); store.toggleLock(record) },
                                preview: { preview(record) }, action: { select(record) },
                                remove: { copyFeedback.cancel(); store.requestRemove(record) })
                    }
                }.padding(8)
            }
            .onChange(of: navigation.keyboardID) { id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: store.history.records.map(\.id)) { ids in
                if let id = navigation.keyboardID, ids.contains(id) { proxy.scrollTo(id) }
            }
        }.frame(maxHeight: .infinity)
    }

    private func deletionMessage(_ deletion: ClipboardStore.PendingDeletion) -> String {
        switch deletion {
        case .all: return "锁定记录会保留。系统剪贴板将被清空，之后无法直接粘贴当前内容。"
        case .current: return "系统剪贴板也会被清空，之后无法直接粘贴当前内容。"
        }
    }

    private func deletionTitle(_ deletion: ClipboardStore.PendingDeletion) -> String {
        switch deletion {
        case .all: return "清空未锁定记录和系统剪贴板？"
        case .current: return "删除当前记录并清空系统剪贴板？"
        }
    }
}

private struct ClipRow: View {
    let record: ClipRecord
    let thumbnail: NSImage?
    let timestampReference: Date
    let isCurrent: Bool
    let isCopied: Bool
    let isSelected: Bool
    let hovering: Bool
    let hover: (Bool) -> Void
    let canToggleLock: Bool
    let toggleLock: () -> Void
    let preview: () -> Void
    let action: () -> Void
    let remove: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
          NativeActionArea(accessibilityLabel: isImage ? "放大预览图片" : accessibilityTitle,
                           help: isImage ? "放大预览图片" : "恢复到剪贴板",
                           action: isImage ? preview : action) {
              ZStack(alignment: .bottomTrailing) {
                  RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08))
                  if let thumbnail {
                      Image(nsImage: thumbnail).resizable().scaledToFit().padding(3)
                  } else {
                      Image(systemName: isImage ? "photo" : "text.alignleft")
                          .font(.title3).foregroundStyle(.secondary)
                          .frame(maxWidth: .infinity, maxHeight: .infinity)
                  }
                  if isImage {
                      Image(systemName: "plus.magnifyingglass")
                          .font(.system(size: 10, weight: .semibold))
                          .padding(4).background(.regularMaterial, in: Circle())
                          .opacity(hovering ? 1 : 0.65)
                  }
              }.frame(width: 52, height: 52)
          }.interactiveCursor()
              .padding(.leading, 10).padding(.trailing, 12)
          NativeActionArea(accessibilityLabel: accessibilityTitle, help: "恢复到剪贴板", action: action) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    switch record.content {
                    case .text(let text):
                        Text(String(text.prefix(200)).replacingOccurrences(of: "\n", with: " "))
                            .font(.system(size: 13)).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    case .image(let data, _):
                        Text("图片").font(.system(size: 13, weight: .medium))
                        Text(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        Text(RecordTimestamp.string(for: record.copiedAt, relativeTo: timestampReference))
                            .font(.system(size: 10)).foregroundStyle(.tertiary)
                        if isCurrent {
                            Text("当前")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Color.accentColor.opacity(0.10), in: Capsule())
                                .help("与系统剪贴板当前内容一致")
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .opacity(isCopied ? 0 : 1)
            .overlay {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.green)
                    Text("Copied").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                }
                .opacity(isCopied ? 1 : 0)
                .scaleEffect(reduceMotion || isCopied ? 1 : 0.9)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .animation(.easeOut(duration: 0.16), value: isCopied)
            .padding(.vertical, 10).padding(.trailing, 10).frame(height: 72)
            .contentShape(Rectangle())
          }
          .interactiveCursor()
          Button(action: toggleLock) {
              Image(systemName: record.isLocked ? "lock.fill" : "lock.open")
                  .font(.system(size: 12))
                  .foregroundStyle(record.isLocked ? Color.accentColor : Color.secondary.opacity(canToggleLock ? 1 : 0.35))
                  .frame(width: 28, height: 32).contentShape(Rectangle())
          }.buttonStyle(HoverButtonStyle(horizontalPadding: 0, verticalPadding: 0))
              .disabled(!canToggleLock)
              .help(record.isLocked ? "解锁记录" : (canToggleLock ? "锁定记录，防止被新内容替换" : "最多锁定 7 条，请先解锁一条"))
              .accessibilityLabel(record.isLocked ? "解锁记录" : "锁定记录")
          Button(action: remove) {
              Image(systemName: "trash").font(.system(size: 12))
                  .frame(width: 28, height: 32).contentShape(Rectangle())
          }.buttonStyle(HoverButtonStyle(tint: .red, horizontalPadding: 0, verticalPadding: 0))
              .disabled(record.isLocked)
              .help(record.isLocked ? "请先解锁再删除" : "删除这条记录").accessibilityLabel("删除这条记录")
              .padding(.trailing, 6)
        }
        .background(Color.accentColor.opacity(isSelected ? 0.15 : (hovering ? 0.10 : 0)),
                    in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.accentColor.opacity(isSelected ? 0.55 : 0), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .onContinuousHover { phase in
            switch phase {
            case .active: hover(true)
            case .ended: hover(false)
            }
        }
    }

    private var isImage: Bool {
        if case .image = record.content { return true }
        return false
    }

    private var accessibilityTitle: String {
        if isCopied { return "已复制到剪贴板" }
        let prefix = isCurrent ? "当前剪贴板，" : ""
        switch record.content {
        case .text(let text): return "\(prefix)恢复文字：\(String(text.prefix(100)))"
        case .image: return "\(prefix)恢复图片到剪贴板"
        }
    }
}
