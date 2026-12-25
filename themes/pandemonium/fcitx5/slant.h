/*
 * SPDX-FileCopyrightText: 2026 Mufumoca
 *
 * SPDX-License-Identifier: LGPL-2.1-or-later
 *
 * The slanted candidate window of the Pandemonium theme: layout, motion and
 * painting. Everything is moved by springs, so a keystroke only changes where
 * they pull and quick typing blends into one movement.
 */
#ifndef _PANDEMONIUM_SLANT_H_
#define _PANDEMONIUM_SLANT_H_

#include <chrono>
#include <memory>
#include <string>
#include <utility>
#include <vector>
#include <cairo.h>
#include <pango/pango.h>
#include "fcitx-utils/rect.h"

namespace fcitx::pandemoniumui {

struct SlantRow {
    std::string label;
    std::string text;
    std::string comment;
};

struct SlantScene {
    std::string upper; // what is being typed
    int cursor = -1;   // byte offset of the caret in upper
    std::string lower;
    std::vector<SlantRow> rows;
    int highlight = -1;
    bool vertical = true;
    bool hasPrev = false;
    bool hasNext = false;
};

struct Spring {
    double at = 0;
    double speed = 0;
    void set(double value) {
        at = value;
        speed = 0;
    }
    // Exact solution, so the motion is the same at 60 and 180 Hz. Returns true
    // while it still moves.
    bool step(double goal, double pull, double damping, double dt, double eps);
};

class Slant {
public:
    explicit Slant(PangoContext *context) : context_(context) {}

    void lay(SlantScene scene, double fontSize);
    void setHighlight(int index);
    void paint(cairo_t *cr);
    void reset();

    bool moving() const { return moving_; }
    // Room the window needs right now; it shrinks only once all is at rest
    std::pair<int, int> size() const;

    const std::vector<Rect> &regions() const { return regions_; }
    const Rect &prevRegion() const { return prev_; }
    const Rect &nextRegion() const { return next_; }

private:
    struct Unref {
        void operator()(PangoLayout *layout) const { g_object_unref(layout); }
    };
    struct Ink {
        std::string string;
        std::unique_ptr<PangoLayout, Unref> layout;
        int width = 0;
        int height = 0;
    };
    enum class Face { Text, Label, Comment, Typed };

    struct Cell {
        std::string key;
        Ink label;
        Ink text;
        Ink comment;
        double goalX = 0;
        double goalY = 0;
        double width = 0;
        double height = 0;
        double wait = 0;
        bool away = false;
        Spring x;
        Spring y;
        Spring show;
    };
    struct Letter {
        Ink ink;
        double goal = 0;
        double wait = 0;
        bool away = false;
        Spring x;
        Spring show;
    };

    void write(Ink &ink, const std::string &string, Face face) const;
    void spell(bool first);
    void step(double dt);
    double lean(double y) const;
    void drawInk(cairo_t *cr, const Ink &ink, double x, double y, double scale,
                 bool still) const;

    PangoContext *context_;
    SlantScene scene_;
    double fontSize_ = 11;
    std::vector<Cell> cells_;
    std::vector<Letter> letters_;
    Ink lower_;
    std::vector<Rect> regions_;
    Rect prev_;
    Rect next_;

    bool shown_ = false;
    bool moving_ = false;
    std::chrono::steady_clock::time_point last_;

    double line_ = 20;
    double bar_ = 0;     // height of the red bar, 0 without one
    double rowsTop_ = 0; // where the candidates start
    double goalW_ = 0;
    double goalH_ = 0;
    double goalCaret_ = 0;
    Spring w_, h_, come_, pulse_, caret_;
    Spring markX_, markY_, markW_, markH_, mark_;
};

} // namespace fcitx::pandemoniumui

#endif
