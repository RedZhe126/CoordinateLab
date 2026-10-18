import MapKit
import SwiftUI

struct PlaceSearchView: View {
    private enum InputMode: String, CaseIterable, Identifiable {
        case search = "搜尋地點"
        case coordinate = "輸入座標"
        var id: Self { self }
    }

    let title: String
    let onSelect: (SelectedPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var search = PlaceSearchService()
    @State private var inputMode: InputMode = .search
    @State private var coordinateInput = ""
    @State private var coordinateError: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("設定方式", selection: $inputMode) {
                    ForEach(InputMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 10)

                if inputMode == .coordinate {
                    coordinateForm
                } else if search.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(
                        "搜尋 Apple 地圖",
                        systemImage: "magnifyingglass",
                        description: Text("輸入地點名稱或地址；也可切換到座標輸入。")
                    )
                } else if search.suggestions.isEmpty {
                    ContentUnavailableView.search(text: search.query)
                } else {
                    List(search.suggestions, id: \.self) { suggestion in
                        Button {
                            Task {
                                if let place = await search.resolve(suggestion) {
                                    onSelect(place)
                                    dismiss()
                                }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(suggestion.title)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .disabled(search.isResolving)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $search.query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "地點名稱或地址"
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .alert("目前無法搜尋", isPresented: Binding(
                get: { search.errorMessage != nil },
                set: { if !$0 { search.errorMessage = nil } }
            )) {
                Button("好") { search.errorMessage = nil }
            } message: {
                Text(search.errorMessage ?? "請稍後再試。")
            }
        }
    }

    private var coordinateForm: some View {
        Form {
            Section("WGS 84 座標") {
                TextField("緯度, 經度", text: $coordinateInput)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { normalizeCoordinateInput() }

                if let coordinate = parsedCoordinate {
                    LabeledContent("自動轉換") {
                        Text(CoordinateParser.formatted(coordinate))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button("使用此座標") { selectCoordinate() }
                    .frame(maxWidth: .infinity)
                    .disabled(parsedCoordinate == nil)
            } footer: {
                Text("可連續輸入或貼上「緯度, 經度」，也支援空格、全形逗號或帶 lat/lng 標籤；會自動轉為 6 位小數的 WGS 84 格式。")
            }
        }
        .alert("座標無效", isPresented: Binding(
            get: { coordinateError != nil },
            set: { if !$0 { coordinateError = nil } }
        )) {
            Button("好") { coordinateError = nil }
        } message: {
            Text(coordinateError ?? "請檢查輸入內容。")
        }
    }

    private var parsedCoordinate: CLLocationCoordinate2D? {
        CoordinateParser.parse(coordinateInput)
    }

    private func selectCoordinate() {
        guard let coordinate = parsedCoordinate else {
            coordinateError = "緯度須介於 -90 到 90，經度須介於 -180 到 180。"
            return
        }
        let text = CoordinateParser.formatted(coordinate)
        onSelect(SelectedPlace(name: "自訂座標", subtitle: text, coordinate: coordinate))
        dismiss()
    }

    private func normalizeCoordinateInput() {
        guard let coordinate = parsedCoordinate else { return }
        coordinateInput = CoordinateParser.formatted(coordinate)
    }
}
