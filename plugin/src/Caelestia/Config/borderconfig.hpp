#pragma once

#include "settings/objectnode.hpp"
#include "common.hpp"

namespace caelestia::shell::config {

class BorderConfig : public settings::ObjectNode {
    CONFIG_NODE_NO_CTOR(BorderConfig, settings::ObjectNode)
    QML_ANONYMOUS

    CONFIG_PROPERTY(bool, enabled, true)

    CONFIG_PROPERTY(int, thickness, 10)
    CONFIG_PROPERTY(int, rounding, 25)
    CONFIG_PROPERTY(int, smoothing, 20)

    Q_PROPERTY(int minThickness READ minThickness CONSTANT)
    Q_PROPERTY(int effectiveThickness READ effectiveThickness NOTIFY effectiveThicknessChanged)
    Q_PROPERTY(int clampedThickness READ clampedThickness NOTIFY effectiveThicknessChanged)

public:
    explicit BorderConfig(BorderConfig* fallback = nullptr, QObject* parent = nullptr, bool globalOnly = false);
    [[nodiscard]] int effectiveThickness() const;
    [[nodiscard]] static int minThickness();
    [[nodiscard]] int clampedThickness() const;

signals:
    void effectiveThicknessChanged();
};

} // namespace caelestia::shell::config
