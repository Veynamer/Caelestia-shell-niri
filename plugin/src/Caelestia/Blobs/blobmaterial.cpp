#include "blobmaterial.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace caelestia::shell::blobs {

using Qt::StringLiterals::operator""_s;

static_assert(k_maxRects <= 24, "Every exclude mask must be exactly representable as a float");

QSGMaterialType* BlobMaterial::type() const {
    static QSGMaterialType s_type;
    return &s_type;
}

QSGMaterialShader* BlobMaterial::createShader(QSGRendererInterface::RenderMode mode) const {
    Q_UNUSED(mode);
    return new BlobMaterialShader;
}

int BlobMaterial::compare(const QSGMaterial* other) const {
    if (this < other)
        return -1;
    if (this > other)
        return 1;
    return 0;
}

BlobMaterialShader::BlobMaterialShader() {
    setShaderFileName(VertexStage, u":/shaders/blob.vert.qsb"_s);
    setShaderFileName(FragmentStage, u":/shaders/blob.frag.qsb"_s);
}

bool BlobMaterialShader::updateUniformData(RenderState& state, QSGMaterial* newMaterial, QSGMaterial* oldMaterial) {
    Q_UNUSED(oldMaterial);
    auto* mat = static_cast<BlobMaterial*>(newMaterial);
    QByteArray* buf = state.uniformData();
    Q_ASSERT(buf->size() >= 1696);

    if (state.isMatrixDirty()) {
        const QMatrix4x4 m = state.combinedMatrix();
        memcpy(buf->data(), m.constData(), 64);
    }
    if (state.isOpacityDirty()) {
        const float opacity = state.opacity();
        memcpy(buf->data() + 64, &opacity, 4);
    }

    // Padded rect (offset 68)
    memcpy(buf->data() + 68, &mat->m_paddedX, 4);
    memcpy(buf->data() + 72, &mat->m_paddedY, 4);
    memcpy(buf->data() + 76, &mat->m_paddedW, 4);
    memcpy(buf->data() + 80, &mat->m_paddedH, 4);

    // Smooth factor (offset 84)
    memcpy(buf->data() + 84, &mat->m_smoothFactor, 4);

    // Rect count (offset 88)
    memcpy(buf->data() + 88, &mat->m_rectCount, 4);

    // My index (offset 92)
    memcpy(buf->data() + 92, &mat->m_myIndex, 4);

    // Color as vec4 (offset 96, 16 bytes)
    const float color[4] = {
        mat->m_color.redF(),
        mat->m_color.greenF(),
        mat->m_color.blueF(),
        mat->m_color.alphaF(),
    };
    memcpy(buf->data() + 96, color, 16);

    // Has inverted (offset 112)
    memcpy(buf->data() + 112, &mat->m_hasInverted, 4);

    // Inverted radius (offset 116)
    memcpy(buf->data() + 116, &mat->m_invertedRadius, 4);

    // hasSinks at 120 is set after preparing the per-rect limits below.
    // Padding at 124-127 (skip).

    // Inverted outer (offset 128, 16 bytes)
    memcpy(buf->data() + 128, mat->m_invertedOuter, 16);

    // Inverted inner (offset 144, 16 bytes)
    memcpy(buf->data() + 144, mat->m_invertedInner, 16);

    // Border distances depend on panel geometry, not on the fragment position.
    // Compute them once per material update instead of for every shaded pixel.
    const float innerTop = mat->m_invertedInner[1] - mat->m_invertedInner[3];
    const float innerBot = mat->m_invertedInner[1] + mat->m_invertedInner[3];
    const float innerLeft = mat->m_invertedInner[0] - mat->m_invertedInner[2];
    const float innerRight = mat->m_invertedInner[0] + mat->m_invertedInner[2];
    const float outerTop = mat->m_invertedOuter[1] - mat->m_invertedOuter[3];
    const float outerBot = mat->m_invertedOuter[1] + mat->m_invertedOuter[3];
    const float outerLeft = mat->m_invertedOuter[0] - mat->m_invertedOuter[2];
    const float outerRight = mat->m_invertedOuter[0] + mat->m_invertedOuter[2];
    // Keep the circular smin gap-closing offset used by the fragment shader.
    const float preOff = mat->m_smoothFactor * (2.0f - std::sqrt(2.0f)) * 0.5f;
    const auto penetration = [](float value, float limit) {
        return std::min(std::max(value, 0.0f), limit);
    };

    // Rect data (offset 160, each rect = 6 vec4s = 96 bytes)
    const int count = qMin(mat->m_rectCount, k_maxRects);
    int hasSinks = 0;
    for (int i = 0; i < count; ++i) {
        const auto& r = mat->m_rects[i];
        const int base = 160 + i * 96;
        // GLSL 1.20 has no integer bit operations. All 16 mask bits fit exactly
        // in a float, so the shader can test them with arithmetic instead.
        const float maskAsFloat = static_cast<float>(r.excludeMask);
        const float d0[4] = { r.cx, r.cy, r.hw, r.hh };
        const float d1[4] = { maskAsFloat, r.offsetX, r.offsetY, r.minEig };
        const float cx = r.cx + r.offsetX;
        const float cy = r.cy + r.offsetY;
        const float sinks[4] = {
            penetration(innerTop - (cy + r.screenHalfY) - preOff, innerTop - outerTop),
            penetration((cy - r.screenHalfY) - innerBot - preOff, outerBot - innerBot),
            penetration(innerLeft - (cx + r.screenHalfX) - preOff, innerLeft - outerLeft),
            penetration((cx - r.screenHalfX) - innerRight - preOff, outerRight - innerRight),
        };
        const bool affectsBorder = std::ranges::any_of(sinks, [](float value) {
            return value > 0.0f;
        });
        hasSinks |= affectsBorder ? 1 : 0;
        const float d3[4] = { r.screenHalfX, r.screenHalfY, 1.0f / static_cast<float>(1u << i),
            affectsBorder ? 1.0f : 0.0f };
        memcpy(buf->data() + base, d0, 16);
        memcpy(buf->data() + base + 16, d1, 16);
        memcpy(buf->data() + base + 32, r.invDeform, 16);
        memcpy(buf->data() + base + 48, d3, 16);
        memcpy(buf->data() + base + 64, r.radius, 16);
        memcpy(buf->data() + base + 80, sinks, 16);
    }
    memcpy(buf->data() + 120, &hasSinks, 4);

    return true;
}

} // namespace caelestia::shell::blobs
