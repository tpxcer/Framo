import LocalShotEditing
import SwiftUI

struct AnnotationEditorView: View {
    @ObservedObject var model: AnnotationEditorModel

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            AnnotationCanvasView(model: model)

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
        }
        .tint(LocalShotTheme.accent)
    }

    private let toolGroups: [[AnnotationEditorTool]] = [
        [.select, .crop],
        [.arrow, .line, .rectangle, .ellipse],
        [.pen, .highlight],
        [.text, .step],
        [.spotlight, .pixelate, .redaction]
    ]

    private var toolbar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(toolGroups, id: \.self) { group in
                            HStack(spacing: 2) {
                                ForEach(group) { tool in
                                    Button {
                                        model.selectedTool = tool
                                    } label: {
                                        Image(systemName: tool.symbolName)
                                    }
                                    .buttonStyle(
                                        LocalShotIconButtonStyle(
                                            isSelected: model.selectedTool == tool,
                                            isGrouped: true
                                        )
                                    )
                                    .help(tool.label)
                                    .accessibilityLabel(tool.label)
                                }
                            }
                            .padding(3)
                            .background(
                                LocalShotTheme.card,
                                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(LocalShotTheme.cardStroke, lineWidth: 1)
                            }
                        }
                    }
                    .padding(1)
                }

                Button {
                    model.exportAs()
                } label: {
                    Label("导出", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(LocalShotPrimaryButtonStyle(horizontalPadding: 12))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    toolbarCard {
                        HStack(spacing: 6) {
                            ForEach(EditorColorPreset.allCases) { preset in
                                Button {
                                    model.selectedColor = preset
                                } label: {
                                    Circle()
                                        .fill(preset.swiftUIColor)
                                        .overlay {
                                            Circle().stroke(Color.black.opacity(0.15), lineWidth: 1)
                                        }
                                        .frame(width: 18, height: 18)
                                        .padding(2.5)
                                        .overlay {
                                            if model.selectedColor == preset {
                                                Circle().stroke(LocalShotTheme.accentButtonFill, lineWidth: 2)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("颜色 \(preset.rawValue)")
                            }
                        }
                        .padding(.horizontal, 4)
                    }

                toolbarCard {
                    HStack(spacing: 8) {
                        LocalShotSlider(
                            value: $model.lineWidth,
                            range: 2...12,
                            step: 1,
                            label: "线宽或工具大小",
                            formattedValue: "\(Int(model.lineWidth)) pt"
                        )
                        .frame(width: 96)
                        .help("线宽或工具大小")

                        LocalShotTag(text: "\(Int(model.lineWidth)) pt")
                            .frame(minWidth: 42, alignment: .trailing)
                    }
                    .padding(.horizontal, 6)
                }

                if model.selectedTool == .line {
                    toolbarCard {
                        Button {
                            model.lineIsDashed.toggle()
                        } label: {
                            Image(systemName: "line.diagonal")
                        }
                        .buttonStyle(LocalShotIconButtonStyle(isSelected: model.lineIsDashed, isGrouped: true))
                        .help(model.lineIsDashed ? "使用虚线" : "使用实线")
                        .accessibilityLabel("切换实线或虚线")
                        .accessibilityValue(model.lineIsDashed ? "虚线" : "实线")
                    }
                }

                if model.selectedTool == .text {
                    TextField("文字内容", text: $model.textDraft)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 150)
                }

                if model.selectedTool == .pixelate {
                    Picker("效果", selection: $model.pixelateEffect) {
                        Text("马赛克").tag(PixelateEffect.mosaic)
                        Text("模糊").tag(PixelateEffect.blur)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 136)
                }

                    Spacer(minLength: 8)

                    toolbarCard {
                        HStack(spacing: 2) {
                            Button {
                                model.undo()
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                            }
                            .disabled(!model.canUndo)
                            .help("撤销")
                            .accessibilityLabel("撤销")

                            Button {
                                model.redo()
                            } label: {
                                Image(systemName: "arrow.uturn.forward")
                            }
                            .disabled(!model.canRedo)
                            .help("重做")
                            .accessibilityLabel("重做")
                        }
                        .buttonStyle(LocalShotIconButtonStyle(isGrouped: true))
                    }

                toolbarCard {
                    HStack(spacing: 2) {
                        Button(role: .destructive) {
                            model.deleteSelected()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .disabled(model.selectedAnnotationID == nil)
                        .help("删除所选标注")
                        .accessibilityLabel("删除所选标注")

                        if let rotationDegrees = model.selectedRotationDegrees {
                            Button {
                                model.rotateSelected(by: .pi / 2)
                            } label: {
                                Image(systemName: "rotate.left")
                            }
                            .help("向左旋转 90°")
                            .accessibilityLabel("所选标注向左旋转 90 度")

                            Text("\(rotationDegrees)°")
                                .font(.caption.monospacedDigit())
                                .frame(minWidth: 32)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("当前旋转角度 \(rotationDegrees) 度")

                            Button {
                                model.rotateSelected(by: -.pi / 2)
                            } label: {
                                Image(systemName: "rotate.right")
                            }
                            .help("向右旋转 90°")
                            .accessibilityLabel("所选标注向右旋转 90 度")

                            Button {
                                model.resetSelectedRotation()
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                            }
                            .disabled(rotationDegrees == 0)
                            .help("重置旋转")
                            .accessibilityLabel("重置所选标注旋转")
                        }

                        Button(role: .destructive) {
                            model.clear()
                        } label: {
                            Image(systemName: "trash.slash")
                        }
                        .help("清除全部标注")
                        .accessibilityLabel("清除全部标注")

                        if model.hasCrop {
                            Button {
                                model.resetCrop()
                            } label: {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                            }
                            .help("恢复完整图片范围")
                            .accessibilityLabel("重置裁剪")
                        }
                    }
                    .buttonStyle(LocalShotIconButtonStyle(isGrouped: true))
                }
                }
                .padding(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(height: 100)
        .background(LocalShotBackground().ignoresSafeArea(edges: .top))
    }

    private func toolbarCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return content()
            .padding(3)
            .background(LocalShotTheme.card, in: shape)
            .overlay {
                shape.stroke(LocalShotTheme.cardStroke, lineWidth: 1)
            }
    }
}
