/*
 * SPDX-FileCopyrightText: 2026 Mufumoca
 *
 * SPDX-License-Identifier: LGPL-2.1-or-later
 */
#include "slant.h"
#include <algorithm>
#include <cmath>
#include <unordered_map>
#include <glib.h>
#include <pango/pangocairo.h>

namespace fcitx::pandemoniumui {

namespace {

struct Rgb {
    double r, g, b;
};
constexpr Rgb Ink_{0x12 / 255.0, 0x0B / 255.0, 0x0E / 255.0};
constexpr Rgb Paper{0xF6 / 255.0, 0xE8 / 255.0, 0xED / 255.0};
constexpr Rgb Red{0xFC / 255.0, 0x01 / 255.0, 0x5A / 255.0};
constexpr Rgb Dim{0x8F / 255.0, 0x74 / 255.0, 0x80 / 255.0};
constexpr Rgb DimDark{0x6B / 255.0, 0x45 / 255.0, 0x52 / 255.0};
constexpr Rgb White{1, 1, 1};

constexpr double PanelSlope = 0.1;
constexpr double BarSlope = 0.2;
constexpr double Shadow = 5;
constexpr double Side = 9; // how far the red bar sticks out of the panel
constexpr double PadLeft = 15;
constexpr double PadRight = 20;
constexpr double LabelGap = 9;
constexpr double CommentGap = 11;

Rgb mix(const Rgb &a, const Rgb &b, double f) {
    f = std::clamp(f, 0.0, 1.0);
    return {a.r + ((b.r - a.r) * f), a.g + ((b.g - a.g) * f),
            a.b + ((b.b - a.b) * f)};
}

void color(cairo_t *cr, const Rgb &c, double alpha = 1) {
    cairo_set_source_rgba(cr, c.r, c.g, c.b, alpha);
}

// Parallelogram leaning right; x is its lower left corner
void slab(cairo_t *cr, double x, double y, double w, double h, double slope) {
    cairo_new_path(cr);
    cairo_move_to(cr, x + (slope * h), y);
    cairo_line_to(cr, x + (slope * h) + w, y);
    cairo_line_to(cr, x + w, y + h);
    cairo_line_to(cr, x, y + h);
    cairo_close_path(cr);
}

void arrow(cairo_t *cr, double x, double y, double size, bool right) {
    cairo_new_path(cr);
    cairo_move_to(cr, right ? x : x + size, y);
    cairo_line_to(cr, right ? x + size : x, y + (size * 0.62));
    cairo_line_to(cr, right ? x : x + size, y + (size * 1.24));
    cairo_close_path(cr);
}

} // namespace

bool Spring::step(double goal, double pull, double damping, double dt,
                  double eps) {
    const double d = at - goal;
    const double v = speed;
    if (std::abs(d) < eps && std::abs(v) < eps * 20) {
        set(goal);
        return false;
    }
    const double e = std::exp(-damping * pull * dt);
    if (damping >= 1) {
        const double c = v + (pull * d);
        at = goal + ((d + (c * dt)) * e);
        speed = (v - (pull * c * dt)) * e;
    } else {
        const double f = pull * std::sqrt(1 - (damping * damping));
        const double co = std::cos(f * dt);
        const double si = std::sin(f * dt);
        at = goal + (e * ((d * co) + ((v + (damping * pull * d)) / f * si)));
        speed = e * ((v * co) -
                     (((damping * pull * v) + (pull * pull * d)) / f * si));
    }
    return true;
}

void Slant::write(Ink &ink, const std::string &string, Face face) const {
    if (ink.layout && ink.string == string) {
        return;
    }
    ink.string = string;
    ink.layout.reset(pango_layout_new(context_));
    auto *font = pango_font_description_new();
    double size = fontSize_;
    switch (face) {
    case Face::Text:
        pango_font_description_set_family(font, "Source Han Sans CN,sans");
        pango_font_description_set_weight(font, PANGO_WEIGHT_BOLD);
        break;
    case Face::Label:
        pango_font_description_set_family(font, "C059,serif");
        pango_font_description_set_weight(font, PANGO_WEIGHT_BOLD);
        pango_font_description_set_style(font, PANGO_STYLE_ITALIC);
        break;
    case Face::Comment:
        pango_font_description_set_family(font, "Source Han Sans CN,sans");
        pango_font_description_set_weight(font, PANGO_WEIGHT_MEDIUM);
        size *= 0.74;
        break;
    case Face::Typed:
        pango_font_description_set_family(font, "Source Han Sans CN,sans");
        pango_font_description_set_weight(font, PANGO_WEIGHT_HEAVY);
        break;
    }
    pango_font_description_set_size(font, size * PANGO_SCALE);
    pango_layout_set_font_description(ink.layout.get(), font);
    pango_font_description_free(font);
    pango_layout_set_text(ink.layout.get(), string.data(), string.size());
    pango_layout_get_pixel_size(ink.layout.get(), &ink.width, &ink.height);
}

double Slant::lean(double y) const { return PanelSlope * (h_.at - y); }

// Letters found in both texts in the same order keep their identity, so when the
// engine only moves the spaces the letters slide instead of being typed again
void Slant::spell(bool first) {
    Ink whole;
    write(whole, scene_.upper, Face::Typed);
    const auto x = [&whole](int byte) {
        PangoRectangle pos;
        pango_layout_index_to_pos(whole.layout.get(), byte, &pos);
        return static_cast<double>(pos.x) / PANGO_SCALE;
    };
    std::vector<std::pair<std::string, double>> now;
    const char *start = scene_.upper.c_str();
    if (scene_.upper.size() > 90 ||
        scene_.upper.find('\n') != std::string::npos) {
        now.emplace_back(scene_.upper, 0);
    } else {
        for (const char *c = start; *c; c = g_utf8_next_char(c)) {
            now.emplace_back(std::string(c, g_utf8_next_char(c)), x(c - start));
        }
    }

    std::vector<Letter> old;
    std::vector<Letter> gone;
    for (auto &letter : letters_) {
        (letter.away ? gone : old).push_back(std::move(letter));
    }
    letters_.clear();
    const size_t n = old.size();
    const size_t m = now.size();
    std::vector<std::vector<int>> common(n + 1, std::vector<int>(m + 1, 0));
    for (size_t i = n; i-- > 0;) {
        for (size_t k = m; k-- > 0;) {
            common[i][k] = old[i].ink.string == now[k].first
                               ? common[i + 1][k + 1] + 1
                               : std::max(common[i + 1][k], common[i][k + 1]);
        }
    }
    std::vector<Letter> kept;
    size_t i = 0;
    int fresh = 0;
    for (size_t k = 0; k < m; k++) {
        while (i < n && old[i].ink.string != now[k].first &&
               common[i + 1][k] >= common[i][k + 1]) {
            old[i].away = true;
            gone.push_back(std::move(old[i++]));
        }
        if (i < n && old[i].ink.string == now[k].first) {
            kept.push_back(std::move(old[i++]));
        } else {
            Letter letter;
            write(letter.ink, now[k].first, Face::Typed);
            letter.x.set(now[k].second);
            letter.show.set(first ? 0.5 : 0.2);
            letter.wait = std::min(0.05, fresh++ * 0.012);
            kept.push_back(std::move(letter));
        }
        kept.back().goal = now[k].second;
    }
    for (; i < n; i++) {
        old[i].away = true;
        gone.push_back(std::move(old[i]));
    }
    for (size_t k = gone.size() > 12 ? gone.size() - 12 : 0; k < gone.size();
         k++) {
        letters_.push_back(std::move(gone[k]));
    }
    for (auto &letter : kept) {
        letters_.push_back(std::move(letter));
    }
    const int cursor =
        scene_.cursor < 0 ? static_cast<int>(scene_.upper.size())
                          : std::min<int>(scene_.cursor, scene_.upper.size());
    goalCaret_ = now.empty() ? 0 : x(cursor);
}

void Slant::lay(SlantScene scene, double fontSize) {
    const bool first = !shown_;
    const bool typed = scene.upper != scene_.upper;
    if (fontSize != fontSize_ || scene.vertical != scene_.vertical) {
        cells_.clear();
        letters_.clear();
    }
    scene_ = std::move(scene);
    fontSize_ = fontSize;

    Ink probe;
    write(probe, "国g", Face::Text);
    line_ = probe.height;

    // ── Sizes ──
    spell(first);
    double typedW = 0;
    for (const auto &letter : letters_) {
        if (!letter.away) {
            typedW = std::max(typedW, letter.goal + letter.ink.width);
        }
    }
    const bool pages = scene_.hasPrev || scene_.hasNext;
    bar_ = scene_.upper.empty() ? 0 : line_ + 8;
    write(lower_, scene_.lower, Face::Comment);
    const double lowerH = scene_.lower.empty() ? 0 : lower_.height + 8;
    rowsTop_ = (bar_ > 0 ? bar_ + 9 : 7) + lowerH;

    std::unordered_map<std::string, size_t> seated;
    for (size_t i = 0; i < cells_.size(); i++) {
        if (!cells_[i].away) {
            seated[cells_[i].key] = i;
        }
    }
    std::unordered_map<std::string, int> seen;
    std::vector<Cell> next;
    double widest = 0;
    double x = 0;
    double y = rowsTop_;
    double tallest = 0;
    for (size_t i = 0; i < scene_.rows.size(); i++) {
        const auto &row = scene_.rows[i];
        const auto key = row.text + "#" + std::to_string(seen[row.text]++);
        Cell cell;
        const auto iter = seated.find(key);
        const bool kept = iter != seated.end();
        if (kept) {
            cell = std::move(cells_[iter->second]);
            cells_[iter->second].key.clear();
        }
        cell.key = key;
        write(cell.label, row.label, Face::Label);
        write(cell.text, row.text, Face::Text);
        write(cell.comment, row.comment, Face::Comment);
        cell.width = PadLeft + cell.label.width +
                     (cell.label.width ? LabelGap : 0) + cell.text.width +
                     (cell.comment.width ? CommentGap + cell.comment.width : 0) +
                     PadRight;
        cell.height = std::max(cell.text.height, cell.comment.height) + 11;
        cell.goalX = scene_.vertical ? 0 : x;
        cell.goalY = scene_.vertical ? y : rowsTop_;
        if (!kept) {
            cell.x.set(cell.goalX);
            cell.y.set(cell.goalY);
            // The selected one is what gets read, so it is there almost at once
            const bool main = static_cast<int>(i) == scene_.highlight;
            cell.show.set(first ? 0 : main ? 0.6 : 0.3);
            cell.wait = main ? 0 : std::min(0.06, i * 0.01);
        }
        widest = std::max(widest, cell.width);
        tallest = std::max(tallest, cell.height);
        x += cell.width - 6;
        y += cell.height;
        next.push_back(std::move(cell));
    }
    std::vector<Cell> gone;
    for (auto &cell : cells_) {
        if (cell.key.empty()) {
            continue;
        }
        cell.away = true;
        gone.push_back(std::move(cell));
    }
    cells_.clear();
    for (size_t i = gone.size() > 9 ? gone.size() - 9 : 0; i < gone.size();
         i++) {
        cells_.push_back(std::move(gone[i]));
    }
    const double rowsW = scene_.vertical ? widest : x + 6;
    const double rowsH = scene_.vertical ? y - rowsTop_ : tallest;
    if (!scene_.vertical) {
        for (auto &cell : next) {
            cell.height = tallest;
        }
    }
    for (auto &cell : next) {
        cells_.push_back(std::move(cell));
    }

    const bool body = !scene_.rows.empty() || lowerH > 0;
    goalW_ = std::max({rowsW, typedW + 34 + (pages ? 44 : 0),
                       lowerH > 0 ? lower_.width + PadLeft + PadRight : 0.0,
                       body ? 96.0 : 0.0});
    goalH_ = body ? rowsTop_ + rowsH + 8 : bar_;

    if (first) {
        shown_ = true;
        w_.set(goalW_);
        h_.set(goalH_);
        come_.set(0);
        pulse_.set(0);
        caret_.set(goalCaret_);
        mark_.set(0);
        last_ = std::chrono::steady_clock::now();
    } else if (!moving_) {
        // Carry on from here instead of counting the time spent at rest
        last_ = std::chrono::steady_clock::now();
    }
    if (typed && !first) {
        pulse_.speed += 14;
    }

    // ── Where clicks land: the places at rest ──
    regions_.clear();
    const int full = std::ceil(goalW_ + (2 * Side) + (PanelSlope * goalH_));
    for (const auto &cell : cells_) {
        if (cell.away) {
            continue;
        }
        Rect region;
        region
            .setPosition(scene_.vertical ? 0
                                         : Side + cell.goalX +
                                               (PanelSlope * tallest / 2),
                         cell.goalY)
            .setSize(scene_.vertical ? full : cell.width - 6, cell.height);
        regions_.push_back(region);
    }
    prev_ = Rect();
    next_ = Rect();
    if (pages && bar_ > 0) {
        const int right = Side + (PanelSlope * goalH_) + goalW_;
        prev_.setPosition(right - 44, 0).setSize(20, bar_);
        next_.setPosition(right - 24, 0).setSize(24, bar_);
    }
    setHighlight(scene_.highlight);
    moving_ = true;
}

void Slant::setHighlight(int index) {
    const bool had = scene_.highlight >= 0 && mark_.at > 0.01;
    scene_.highlight = index;
    int i = 0;
    for (const auto &cell : cells_) {
        if (cell.away || i++ != index) {
            continue;
        }
        if (!had) {
            markX_.set(cell.goalX);
            markY_.set(cell.goalY);
            markW_.set(scene_.vertical ? goalW_ : cell.width);
            markH_.set(cell.height);
        }
    }
    if (!moving_) {
        last_ = std::chrono::steady_clock::now();
        moving_ = true;
    }
}

void Slant::reset() {
    cells_.clear();
    letters_.clear();
    regions_.clear();
    scene_ = SlantScene();
    shown_ = moving_ = false;
}

std::pair<int, int> Slant::size() const {
    const double w = std::max(goalW_, moving_ ? w_.at : 0);
    const double h = std::max(goalH_, moving_ ? h_.at : 0);
    // Room for the lean, the bar standing out on both sides and the shadow
    return {std::ceil(w + (PanelSlope * h) + (2 * Side) + Shadow + 8),
            std::ceil(h + Shadow + 2)};
}

void Slant::step(double dt) {
    bool busy = w_.step(goalW_, 26, 1, dt, 0.1);
    busy = h_.step(goalH_, 26, 1, dt, 0.1) || busy;
    busy = come_.step(1, 24, 0.86, dt, 0.003) || busy;
    busy = pulse_.step(0, 24, 0.7, dt, 0.004) || busy;
    busy = caret_.step(goalCaret_, 34, 1, dt, 0.1) || busy;

    int i = 0;
    bool marked = false;
    for (auto &cell : cells_) {
        if (!cell.away && i++ == scene_.highlight) {
            marked = true;
            busy = markX_.step(cell.goalX, 27, 0.86, dt, 0.1) || busy;
            busy = markY_.step(cell.goalY, 27, 0.86, dt, 0.1) || busy;
            busy = markW_.step(scene_.vertical ? goalW_ : cell.width, 27, 1, dt,
                               0.1) ||
                   busy;
            busy = markH_.step(cell.height, 27, 1, dt, 0.1) || busy;
        }
        busy = cell.x.step(cell.goalX, 24, 1, dt, 0.1) || busy;
        busy = cell.y.step(cell.goalY, 24, 1, dt, 0.1) || busy;
        if (cell.wait > 0) {
            cell.wait -= dt;
            busy = true;
        } else {
            busy = cell.show.step(cell.away ? 0 : 1, cell.away ? 46 : 25,
                                  cell.away ? 1 : 0.82, dt, 0.004) ||
                   busy;
        }
    }
    busy = mark_.step(marked ? 1 : 0, 28, 1, dt, 0.004) || busy;
    std::erase_if(cells_, [](const Cell &cell) {
        return cell.away && cell.show.at < 0.03;
    });

    for (auto &letter : letters_) {
        busy = letter.x.step(letter.goal, 30, 1, dt, 0.05) || busy;
        if (letter.wait > 0) {
            letter.wait -= dt;
            busy = true;
        } else {
            busy = letter.show.step(letter.away ? 0 : 1, letter.away ? 34 : 27,
                                    letter.away ? 1 : 0.62, dt, 0.004) ||
                   busy;
        }
    }
    std::erase_if(letters_, [](const Letter &letter) {
        return letter.away && letter.show.at < 0.03;
    });
    moving_ = busy;
}

void Slant::drawInk(cairo_t *cr, const Ink &ink, double x, double y,
                    double scale, bool still) const {
    if (!ink.layout || ink.string.empty()) {
        return;
    }
    cairo_save(cr);
    if (still) {
        // At rest the text sits on whole pixels, so it is sharp
        cairo_user_to_device(cr, &x, &y);
        double dx;
        double dy;
        cairo_surface_get_device_scale(cairo_get_target(cr), &dx, &dy);
        x = std::round(x * dx) / dx;
        y = std::round(y * dy) / dy;
        cairo_device_to_user(cr, &x, &y);
        cairo_move_to(cr, x, y);
    } else {
        cairo_translate(cr, x + (ink.width / 2.0), y + (ink.height * 0.62));
        cairo_scale(cr, scale, scale);
        cairo_move_to(cr, -ink.width / 2.0, -ink.height * 0.62);
    }
    pango_cairo_show_layout(cr, ink.layout.get());
    cairo_restore(cr);
}

void Slant::paint(cairo_t *cr) {
    cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR);
    cairo_paint(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);
    if (!shown_) {
        return;
    }
    if (moving_) {
        const auto now = std::chrono::steady_clock::now();
        // After a slow frame carry on from where things were
        step(std::clamp(std::chrono::duration<double>(now - last_).count(),
                        0.001, 0.034));
        last_ = now;
    }

    const double w = w_.at;
    const double h = h_.at;
    const bool body = !scene_.rows.empty() || !scene_.lower.empty();
    cairo_push_group(cr);
    cairo_translate(cr, Side - ((1 - come_.at) * 16), 0);

    if (body) {
        const double top = bar_ * 0.45;
        color(cr, Red);
        slab(cr, Shadow, top + Shadow, w, h - top, PanelSlope);
        cairo_fill(cr);
        color(cr, Ink_);
        slab(cr, 0, top, w, h - top, PanelSlope);
        cairo_fill(cr);

        cairo_save(cr);
        slab(cr, 0, top, w, h - top, PanelSlope);
        cairo_clip(cr);
        if (!scene_.lower.empty()) {
            color(cr, Dim);
            const double y = rowsTop_ - lower_.height - 6;
            drawInk(cr, lower_, lean(y + (lower_.height / 2.0)) + PadLeft, y, 1,
                    !moving_);
        }
        const auto drawCell = [&](const Cell &cell) {
            const double mid = cell.y.at + (cell.height / 2);
            // The colours follow the white slab, not the selection
            const double far =
                scene_.vertical
                    ? std::abs(cell.y.at - markY_.at) / (cell.height * 0.8)
                    : std::abs(cell.x.at - markX_.at) / (cell.width * 0.8);
            const double over = cell.away ? 0 : mark_.at * (1 - far);
            const double show = cell.show.at;
            const double alpha = std::clamp(show * 1.35, 0.0, 1.0);
            const bool still = !moving_;
            double x = lean(mid) + cell.x.at + PadLeft +
                       ((1 - show) * (cell.away ? -26 : 34));
            color(cr, mix(DimDark, Red, over), alpha);
            drawInk(cr, cell.label, x, mid - (cell.label.height / 2.0), 1,
                    still);
            x += cell.label.width + (cell.label.width ? LabelGap : 0);
            color(cr, mix(Paper, Ink_, over), alpha);
            drawInk(cr, cell.text, x, mid - (cell.text.height / 2.0), 1, still);
            x += cell.text.width + CommentGap;
            color(cr, mix(Dim, DimDark, over), alpha);
            drawInk(cr, cell.comment, x, mid - (cell.comment.height / 2.0), 1,
                    still);
        };
        for (const auto &cell : cells_) {
            if (cell.away) {
                drawCell(cell);
            }
        }
        if (mark_.at > 0.01) {
            const double mh = markH_.at - 5;
            const double my = markY_.at + 1;
            const double mw = markW_.at - (scene_.vertical ? 13 : 11);
            const double mx =
                lean(my + (mh / 2)) + markX_.at + 5 - (BarSlope * mh / 2);
            color(cr, Red, mark_.at);
            slab(cr, mx + 3, my + 3, mw, mh, BarSlope);
            cairo_fill(cr);
            color(cr, Paper, mark_.at);
            slab(cr, mx, my, mw, mh, BarSlope);
            cairo_fill(cr);
        }
        for (const auto &cell : cells_) {
            if (!cell.away) {
                drawCell(cell);
            }
        }
        cairo_restore(cr);
    }

    if (bar_ > 0) {
        const double bh = bar_ - 4;
        const double grow = std::clamp(pulse_.at, -0.3, 1.0);
        const double bx = lean(bh / 2) - (BarSlope * bh / 2) - (Side * 0.7);
        const double bw = w + (Side * 1.4);
        color(cr, Paper);
        slab(cr, bx + 3 + (grow * 3), 4 + (grow * 2), bw, bh, BarSlope);
        cairo_fill(cr);
        color(cr, Red);
        slab(cr, bx, 0, bw, bh, BarSlope);
        cairo_fill(cr);

        cairo_save(cr);
        slab(cr, bx, 0, bw, bh, BarSlope);
        cairo_clip(cr);
        const double x0 = lean(bh / 2) + 13;
        color(cr, Ink_);
        cairo_rectangle(cr, x0 + caret_.at + 1.5, (bh - (line_ * 0.72)) / 2,
                        2.5, line_ * 0.72);
        cairo_fill(cr);
        for (const auto &letter : letters_) {
            const double show = letter.show.at;
            color(cr, White, std::clamp(show * 1.4, 0.0, 1.0));
            drawInk(cr, letter.ink, x0 + letter.x.at,
                    ((bh - letter.ink.height) / 2.0) +
                        ((1 - show) * (letter.away ? 13 : 11)),
                    letter.away ? 0.6 + (0.4 * show) : 0.45 + (0.55 * show),
                    !moving_);
        }
        if (scene_.hasPrev || scene_.hasNext) {
            const double right = lean(bh / 2) + w;
            const double size = 7;
            const double y = (bh - (size * 1.24)) / 2;
            color(cr, White, scene_.hasPrev ? 1 : 0.35);
            arrow(cr, right - 32, y, size, false);
            cairo_fill(cr);
            color(cr, White, scene_.hasNext ? 1 : 0.35);
            arrow(cr, right - 17, y, size, true);
            cairo_fill(cr);
        }
        cairo_restore(cr);
    }
    cairo_pop_group_to_source(cr);
    cairo_paint_with_alpha(cr, std::clamp(come_.at * 1.7, 0.0, 1.0));
}

} // namespace fcitx::pandemoniumui
