import Charts
import SwiftUI

struct Sparkline: View {
    let points: [Double]
    let color: Color

    var body: some View {
        let low = points.min() ?? 0
        let high = points.max() ?? 1
        let pad = max((high - low) * 0.15, 0.001)
        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { item in
                AreaMark(
                    x: .value("Day", item.offset),
                    yStart: .value("Base", low - pad),
                    yEnd: .value("Value", item.element)
                )
                .foregroundStyle(
                    LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom)
                )
                .interpolationMethod(.catmullRom)

                LineMark(x: .value("Day", item.offset), y: .value("Value", item.element))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.catmullRom)
            }
            if let last = points.last {
                PointMark(x: .value("Day", points.count - 1), y: .value("Value", last))
                    .foregroundStyle(color)
                    .symbolSize(30)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartYScale(domain: (low - pad)...(high + pad))
        .accessibilityHidden(true)
    }
}
