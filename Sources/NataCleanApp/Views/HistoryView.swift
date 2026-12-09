import NataCleanCore
import SwiftUI

struct HistoryView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Riwayat Pembersihan")
                        .font(.title2.weight(.bold))
                    Text("Total ruang dibebaskan sepanjang waktu: \(ByteFormatting.string(from: viewModel.totalFreedEver))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                if !viewModel.history.isEmpty {
                    Button("Hapus Riwayat", role: .destructive) {
                        viewModel.clearHistory()
                    }
                }
            }
            .padding(20)

            Divider()

            if viewModel.history.isEmpty {
                ContentUnavailableView {
                    Label("Belum Ada Riwayat", systemImage: "clock.arrow.circlepath")
                } description: {
                    Text("Riwayat pembersihan akan tercatat otomatis setiap kali kamu membersihkan sampah.")
                }
            } else {
                List(viewModel.history) { entry in
                    HStack(spacing: 12) {
                        Image(systemName: entry.mode == .permanent ? "flame.fill" : "trash.fill")
                            .foregroundStyle(entry.mode == .permanent ? .orange : .accentColor)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text("\(entry.cleanedCount) item dibersihkan")
                                    .font(.body.weight(.medium))
                                Text(entry.mode.shortTitle)
                                    .font(.caption2.weight(.medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Color.secondary.opacity(0.15), in: Capsule())
                            }
                            Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            if entry.freedBytes > 0 {
                                Text(ByteFormatting.string(from: entry.freedBytes))
                                    .font(.body.weight(.semibold))
                                    .monospacedDigit()
                                if entry.trashedBytes > 0 {
                                    Text("+ \(ByteFormatting.string(from: entry.trashedBytes)) ke Trash")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            } else if entry.trashedBytes > 0 {
                                Text("0 B dibebaskan")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                Text("\(ByteFormatting.string(from: entry.trashedBytes)) ke Trash")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            } else {
                                Text(ByteFormatting.string(from: entry.freedBytes))
                                    .font(.body.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
    }
}
