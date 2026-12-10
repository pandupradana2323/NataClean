import NataCleanCore
import SwiftUI

struct HistoryView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: SpatialPalette {
        SpatialPalette(colorScheme: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SpatialGlassCard(cornerRadius: 22, padding: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(viewModel.t("Riwayat Pembersihan", "Cleanup History"), systemImage: "clock.arrow.circlepath")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(
                            viewModel.isTotalFreedLegacyEstimate
                                ? "\(viewModel.t("Total ruang dibebaskan sepanjang waktu", "Total space freed all time")): \(ByteFormatting.string(from: viewModel.totalFreedEver)) (\(viewModel.t("estimasi lama", "legacy estimate")))"
                                : "\(viewModel.t("Total ruang dibebaskan sepanjang waktu", "Total space freed all time")): \(ByteFormatting.string(from: viewModel.totalFreedEver))"
                        )
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                        .monospacedDigit()
                        if viewModel.isTotalFreedLegacyEstimate {
                            Text(viewModel.t(
                                "Termasuk angka historis dari versi sebelum pemisahan Trash dan hapus permanen.",
                                "Includes historical totals from versions prior to separating Trash and permanent delete."
                            ))
                            .font(.caption)
                            .foregroundStyle(palette.tertiaryInk)
                        }
                    }
                    Spacer()

                    Text(ByteFormatting.string(from: viewModel.totalFreedEver))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.spatialGreen)
                        .monospacedDigit()
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(palette.spatialGreen.opacity(0.14), in: Capsule())

                    if !viewModel.history.isEmpty {
                        Button(viewModel.t("Hapus Riwayat", "Clear History"), role: .destructive) {
                            viewModel.clearHistory()
                        }
                        .buttonStyle(SpatialPillButtonStyle(variant: .frosted))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)

            if viewModel.history.isEmpty {
                SpatialEmptyState(
                    title: viewModel.t("Belum Ada Riwayat", "No History Yet"),
                    systemImage: "clock.arrow.circlepath",
                    description: viewModel.t(
                        "Riwayat pembersihan akan tercatat otomatis setiap kali kamu membersihkan sampah.",
                        "Cleanup history is recorded automatically whenever you clean junk."
                    ),
                    iconTint: palette.spatialBlue
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.history) { entry in
                            HStack(spacing: 12) {
                                Image(systemName: entry.mode == .permanent ? "flame.fill" : "trash.fill")
                                    .foregroundStyle(entry.mode == .permanent ? palette.spatialOrange : palette.spatialBlue)
                                    .frame(width: 28, height: 28)
                                    .background(
                                        (entry.mode == .permanent ? palette.spatialOrange : palette.spatialBlue).opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )

                                VStack(alignment: .leading, spacing: 3) {
                                    let isLegacyTrashEntry = entry.mode == .moveToTrash && entry.freedBytes > 0 && entry.trashedBytes == 0
                                    HStack(spacing: 8) {
                                        Text(viewModel.t("\(entry.cleanedCount) item dibersihkan", "\(entry.cleanedCount) items cleaned"))
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(palette.primaryInk)
                                        Text(entry.mode.shortTitle)
                                            .font(.caption2.weight(.medium))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(palette.subtleWellFill, in: Capsule())
                                            .foregroundStyle(palette.secondaryInk)
                                        if isLegacyTrashEntry {
                                            Text(viewModel.t("Estimasi lama", "Legacy estimate"))
                                                .font(.caption2.weight(.medium))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1)
                                                .background(palette.spatialOrange.opacity(0.16), in: Capsule())
                                                .foregroundStyle(palette.spatialOrange)
                                        }
                                    }
                                    Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(palette.secondaryInk)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    if entry.freedBytes > 0 {
                                        Text(ByteFormatting.string(from: entry.freedBytes))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(palette.primaryInk)
                                            .monospacedDigit()
                                        if entry.trashedBytes > 0 {
                                            Text("+ \(ByteFormatting.string(from: entry.trashedBytes)) \(viewModel.t("ke Trash", "to Trash"))")
                                                .font(.caption2)
                                                .foregroundStyle(palette.secondaryInk)
                                                .monospacedDigit()
                                        }
                                    } else if entry.trashedBytes > 0 {
                                        Text(viewModel.t("0 B dibebaskan", "0 B freed"))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(palette.secondaryInk)
                                            .monospacedDigit()
                                        Text("\(ByteFormatting.string(from: entry.trashedBytes)) \(viewModel.t("ke Trash", "to Trash"))")
                                            .font(.caption2)
                                            .foregroundStyle(palette.secondaryInk)
                                            .monospacedDigit()
                                    } else {
                                        Text(ByteFormatting.string(from: entry.freedBytes))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(palette.primaryInk)
                                            .monospacedDigit()
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .spatialGlassCard(cornerRadius: 16, isSubCard: true)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        .background(Color.clear)
    }
}
