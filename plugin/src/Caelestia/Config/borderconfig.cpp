#include "borderconfig.hpp"

#include <algorithm>

namespace caelestia::shell::config {

BorderConfig::BorderConfig(BorderConfig* fallback, QObject* parent, bool globalOnly)
    : settings::ObjectNode(fallback, parent, globalOnly) {
    connect(this, &BorderConfig::enabledChanged, this, &BorderConfig::effectiveThicknessChanged);
    connect(this, &BorderConfig::thicknessChanged, this, &BorderConfig::effectiveThicknessChanged);
}

int BorderConfig::effectiveThickness() const {
    return m_enabled ? std::max(0, m_thickness) : 0;
}

int BorderConfig::minThickness() {
    return 2;
}

int BorderConfig::clampedThickness() const {
    return std::max(minThickness(), effectiveThickness());
}

} // namespace caelestia::shell::config
