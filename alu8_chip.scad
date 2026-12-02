// =====================================================================
//  8-BIT ALU  -  SQUARE QUAD-LEAD IC PACKAGE WITH SILICON DIE
//  Parametric OpenSCAD model (units: millimetres)
//
//  Assembly (bottom to top):
//    lead frame (gull-wing pins) -> package body (cavity) -> die paddle
//    -> silicon die + bond pads -> circuit blocks -> metal interconnect
//    -> gold bond wires -> seal ring -> lid (transparent / removable)
//
//  Circuit blocks on the die (8-bit datapath):
//    REG A, REG B        : 8 D flip-flops each (operand registers)
//    LOGIC UNIT          : AND / OR / XOR / NOT gates per bit
//    ADDER               : 8 ripple-carry full adders
//    MUX 4:1             : 8 trapezoid multiplexer slices
//    ACC                 : 8-bit accumulator register
//    FLAGS               : Z, C, N, V flag registers
//    CONTROL             : standard-cell control / decoder array
//
//  NOTE: block layout is designed for an 8 mm die (die_w = 8). Package,
//  pin and lid dimensions can be changed freely. If you change die_w,
//  bond pads follow it, but the internal block layout stays 8 mm-sized.
//  Vertical layer thicknesses of the die are exaggerated for visibility.
//
//  PREVIEW : F5.   FINAL RENDER : F6 (use the Manifold backend if your
//  OpenSCAD version offers it: Preferences > Features > manifold).
//  EXPORT  : F6, then File > Export > Export as STL (see notes in reply).
// =====================================================================

// ------------------------- 1. DISPLAY OPTIONS -------------------------
// Which part to build. "assembly" builds everything; choose one name to
// export a single part as its own STL.
part = "assembly";   // [assembly, body, seal, lid, paddle, die, blocks, interconnect, wires, pins]

explode          = false;   // true = exploded view
explode_gap      = 7;       // spacing between layers in exploded view (mm)
lid_transparent  = true;    // true = see-through lid, false = opaque metal lid
lid_alpha        = 0.30;    // lid opacity when transparent (0..1)
section_cut      = false;   // true = cut away the front half to show a cross-section
show_labels      = true;    // block labels and lid marking (needs a font; harmless if absent)

show_body         = true;
show_seal         = true;
show_lid          = true;   // set false to remove the top cover
show_paddle       = true;
show_die          = true;
show_blocks       = true;
show_interconnect = true;
show_wires        = true;
show_pins         = true;

package_style = "ceramic";  // "ceramic" or "plastic"

// ------------------------- 2. PACKAGE DIMENSIONS ----------------------
body_w        = 24;     // square body width
body_h        = 2.4;    // body height (without seal ring and lid)
body_corner_r = 1.0;    // vertical-edge rounding
cavity_w      = 16;     // square die cavity
cavity_floor  = 0.8;    // floor thickness under the cavity

seal_outer    = 21;     // outer size of seal ring
seal_t        = 0.3;    // seal ring thickness
lid_w         = 21;     // lid width
lid_t         = 0.8;    // lid thickness
lid_corner_r  = 0.8;

// ------------------------- 3. PIN / LEAD FRAME ------------------------
pins_per_side = 14;     // leads per side (total = 4 x this)
pin_pitch     = 1.27;
pin_w         = 0.45;   // lead width
pin_t         = 0.20;   // lead thickness
finger_len    = 1.5;    // lead finger visible inside the cavity
shoulder      = 1.0;    // distance the lead sticks out past the body
foot_len      = 1.0;    // flat foot length (solder area)
lead_z        = cavity_floor;   // lead height (sits on the cavity ledge)

// ------------------------- 4. DIE / PADDLE ----------------------------
paddle_w      = 9;      // die paddle (copper)
paddle_t      = 0.2;
attach_t      = 0.05;   // die-attach film
die_w         = 8;      // silicon die (layout targets 8 mm)
die_t         = 0.5;
pass_t        = 0.03;   // passivation layer
pad_size      = 0.25;   // bond pad size
pad_edge      = 0.35;   // pad centre distance from die edge
pad_span      = 6.4;    // length along each die edge covered by pads

// ------------------------- 5. CIRCUIT / METAL DETAIL ------------------
blk_base_t = 0.05;      // block base slab
cell_h     = 0.14;      // cell height
trace_w    = 0.03;      // default trace width
trace_t    = 0.03;      // trace thickness
via_d      = 0.026;     // via / post diameter
wire_d     = 0.08;      // bond wire diameter
wire_loop  = 0.5;       // bond wire arch height
wire_segs  = 8;         // segments per bond wire

// ------------------------- 6. COLOURS ---------------------------------
body_color = (package_style == "ceramic") ? [0.88, 0.84, 0.74] : [0.10, 0.10, 0.11];
c_pin    = [0.80, 0.80, 0.84];
c_gold   = [0.95, 0.78, 0.25];
c_copper = [0.72, 0.45, 0.20];
c_si     = [0.55, 0.57, 0.62];
c_pass   = [0.18, 0.24, 0.38];
c_reg    = [0.25, 0.55, 0.95];
c_flag   = [0.25, 0.80, 0.85];
c_add    = [0.95, 0.50, 0.20];
c_logic  = [0.35, 0.78, 0.45];
c_mux    = [0.70, 0.40, 0.85];
c_ctrl   = [[0.85, 0.25, 0.30], [0.65, 0.18, 0.25]];
c_clk    = [0.95, 0.95, 0.95];

// =====================================================================
//  DERIVED VALUES AND HELPER FUNCTIONS
// =====================================================================
gap      = explode ? explode_gap : 0;
z_pins   = -0.5 * gap;
z_paddle =  0.5 * gap;
z_die    =  1.0 * gap;
z_seal   =  1.6 * gap;
z_lid    =  2.4 * gap;

die_base_z    = cavity_floor + paddle_t + attach_t;   // underside of die
die_top_z     = die_base_z + die_t;
die_surface_z = die_top_z + pass_t;                   // origin of circuit layers

function want(n)   = (part == "assembly") || (part == n);
function rot2(a,p) = [p[0]*cos(a) - p[1]*sin(a), p[0]*sin(a) + p[1]*cos(a)];
function pin_y(i)  = (i - (pins_per_side - 1) / 2) * pin_pitch;
function pad_py(i) = (i - (pins_per_side - 1) / 2) * (pad_span / (pins_per_side - 1));
function pad_xy(s,i) = rot2(90 * s, [die_w / 2 - pad_edge, pad_py(i)]);

// metal layers: 1..5 (z of bottom face, colour)
function zl(k) = [0, 0.04, 0.10, 0.22, 0.28, 0.34][k];
function cl(k) = [[0,0,0], [0.78,0.80,0.86], [0.95,0.78,0.25],
                  [0.92,0.52,0.20], [0.85,0.30,0.30], [0.75,0.35,0.85]][k];

// block rectangles on the die: [x0, y0, width, depth]  (die centre = 0,0)
R_REGA  = [-3.0,  2.0, 2.85, 1.0];
R_REGB  = [ 0.15, 2.0, 2.85, 1.0];
R_LOGIC = [-3.0,  0.5, 2.85, 1.0];
R_ADD   = [ 0.15, 0.5, 2.85, 1.0];
R_MUX   = [-3.0, -1.0, 6.0,  1.0];
R_ACC   = [-3.0, -3.0, 2.6,  1.5];
R_FLAG  = [-0.2, -3.0, 1.1,  1.5];
R_CTRL  = [ 1.1, -3.0, 1.9,  1.5];

function cell_area(r)  = [r[0] + 0.03, r[1] + 0.20, r[2] - 0.06, r[3] - 0.24];
function cell_x(r,n,i) = r[0] + 0.03 + (i + 0.5) * (r[2] - 0.06) / n;
function mid_x(r,n,i)  = (cell_x(r,n,i) + cell_x(r,n,i+1)) / 2;

echo(str("Package ", body_w, " x ", body_w, " mm, total pins = ", 4 * pins_per_side));

// =====================================================================
//  2D GATE SYMBOLS (extruded into small 3D gates)
// =====================================================================
module and2d(s) {
    union() {
        translate([0, -s/2]) square([s*0.45, s]);
        translate([s*0.45, 0]) scale([0.65, 1]) circle(d = s, $fn = 24);
    }
}
module or2d(s) {
    difference() {
        hull() {
            translate([0, -s/2]) square([0.02*s, s]);
            translate([0.45*s, 0]) scale([0.6, 1]) circle(d = s, $fn = 24);
        }
        translate([-0.12*s, 0]) scale([0.5, 1]) circle(d = 1.1*s, $fn = 24);
    }
}
module xor2d(s) {
    or2d(s);
    difference() {
        translate([-0.22*s, 0]) scale([0.5, 1]) circle(d = 1.1*s, $fn = 24);
        translate([-0.30*s, 0]) scale([0.5, 1]) circle(d = 1.1*s, $fn = 24);
    }
}
module not2d(s) {
    polygon([[0, -s/2], [0.6*s, 0], [0, s/2]]);
    translate([0.68*s, 0]) circle(d = 0.16*s, $fn = 12);
}
module gate2d(kind, s) {
    if (kind == "and")      and2d(s);
    else if (kind == "or")  or2d(s);
    else if (kind == "xor") xor2d(s);
    else                    not2d(s);
}
// gate pointing along +Y, centred on the origin
module gate3d(kind, s, h) {
    linear_extrude(height = h) rotate(90) translate([-0.38*s, 0]) gate2d(kind, s);
}

// =====================================================================
//  PACKAGE BODY, SEAL RING, LID
// =====================================================================
module rounded_square(w, r, h) {
    hull() for (sx = [-1, 1], sy = [-1, 1])
        translate([sx * (w/2 - r), sy * (w/2 - r), 0]) cylinder(r = r, h = h, $fn = 28);
}

module package_body() {
    color(body_color)
    difference() {
        rounded_square(body_w, body_corner_r, body_h);
        // die cavity
        translate([-cavity_w/2, -cavity_w/2, cavity_floor]) cube([cavity_w, cavity_w, body_h]);
        // pin-1 corner chamfer
        translate([-body_w/2, body_w/2, -1]) rotate([0, 0, 45]) cube([2.4, 2.4, body_h + 2]);
    }
}

module seal_ring() {
    color([0.70, 0.65, 0.40])
    translate([0, 0, body_h])
    difference() {
        translate([-seal_outer/2, -seal_outer/2, 0]) cube([seal_outer, seal_outer, seal_t]);
        translate([-cavity_w/2, -cavity_w/2, -0.01]) cube([cavity_w, cavity_w, seal_t + 0.02]);
    }
}

module lid_solid() {
    difference() {
        rounded_square(lid_w, lid_corner_r, lid_t);
        // pin-1 dimple
        translate([-lid_w/2 + 2.2, lid_w/2 - 2.2, lid_t - 0.15]) cylinder(d = 1.2, h = 0.3, $fn = 32);
        // engraved marking
        if (show_labels)
            translate([0, 0, lid_t - 0.1]) linear_extrude(height = 0.2)
                text("8-BIT ALU", size = 2.0, halign = "center", valign = "center");
    }
}

module lid() {
    translate([0, 0, body_h + seal_t]) {
        if (lid_transparent) color([0.55, 0.80, 1.0, lid_alpha]) lid_solid();
        else                 color([0.70, 0.70, 0.74])           lid_solid();
    }
}

// =====================================================================
//  LEAD FRAME / PINS  (gull-wing, 4 sides)
// =====================================================================
module lead() {            // built along +X, centred on Y = 0
    tip = cavity_w/2 - finger_len;
    xo  = body_w/2 + shoulder;
    // finger + shoulder (horizontal)
    translate([tip, -pin_w/2, lead_z]) cube([xo - tip, pin_w, pin_t]);
    // vertical leg
    translate([xo - pin_t, -pin_w/2, 0]) cube([pin_t, pin_w, lead_z + pin_t]);
    // flat foot
    translate([xo - pin_t, -pin_w/2, 0]) cube([pin_t + foot_len, pin_w, pin_t]);
}

module lead_frame() {
    color(c_pin)
    for (s = [0:3]) rotate([0, 0, 90 * s])
        for (i = [0:pins_per_side - 1])
            translate([0, pin_y(i), 0]) lead();
}

// =====================================================================
//  DIE PADDLE, SILICON DIE, BOND PADS
// =====================================================================
module die_paddle() {
    color(c_copper)
    translate([-paddle_w/2, -paddle_w/2, cavity_floor]) cube([paddle_w, paddle_w, paddle_t]);
}

module bond_pads() {
    color(c_gold)
    for (s = [0:3]) for (i = [0:pins_per_side - 1]) {
        p = pad_xy(s, i);
        translate([p[0] - pad_size/2, p[1] - pad_size/2, die_top_z])
            cube([pad_size, pad_size, pass_t + 0.03]);
    }
}

module die_seal_ring() {
    color(cl(1))
    translate([-(die_w - 0.12)/2, -(die_w - 0.12)/2, die_top_z])
    difference() {
        cube([die_w - 0.12, die_w - 0.12, pass_t + 0.02]);
        translate([0.06, 0.06, -0.01]) cube([die_w - 0.24, die_w - 0.24, pass_t + 0.05]);
    }
}

module silicon_die() {
    // die-attach film
    color([0.25, 0.25, 0.28])
        translate([-die_w/2, -die_w/2, cavity_floor + paddle_t]) cube([die_w, die_w, attach_t]);
    // silicon substrate
    color(c_si)
        translate([-die_w/2, -die_w/2, die_base_z]) cube([die_w, die_w, die_t]);
    // passivation
    color(c_pass)
        translate([-die_w/2 + 0.03, -die_w/2 + 0.03, die_top_z]) cube([die_w - 0.06, die_w - 0.06, pass_t]);
    die_seal_ring();
    bond_pads();
}

// =====================================================================
//  BOND WIRES  (die pad -> lead finger)
// =====================================================================
module wire(a, b) {
    pts = [for (k = [0:wire_segs]) let(t = k / wire_segs) a + (b - a) * t + [0, 0, wire_loop * sin(180 * t)]];
    for (k = [0:wire_segs - 1])
        hull() {
            translate(pts[k])     sphere(d = wire_d, $fn = 6);
            translate(pts[k + 1]) sphere(d = wire_d, $fn = 6);
        }
}

module bond_wires() {
    color(c_gold)
    for (s = [0:3]) for (i = [0:pins_per_side - 1]) {
        p = pad_xy(s, i);
        f = rot2(90 * s, [cavity_w/2 - finger_len + 0.35, pin_y(i)]);
        wire([p[0], p[1], die_top_z + pass_t + 0.03 + z_die],
             [f[0], f[1], lead_z + pin_t + z_pins]);
    }
}

// =====================================================================
//  CIRCUIT CELLS
// =====================================================================
module ff_cell(w, d, col) {                      // D flip-flop: master + slave latch
    color(col) {
        translate([-w/2, -d/2, 0]) cube([w, d, cell_h * 0.45]);
        translate([-w*0.42, -d*0.44, cell_h*0.45]) cube([w*0.84, d*0.40, cell_h*0.55]);
        translate([-w*0.42,  d*0.04, cell_h*0.45]) cube([w*0.84, d*0.40, cell_h*0.55]);
    }
    color(c_clk) translate([0, 0, cell_h * 0.45]) cylinder(d = w * 0.25, h = cell_h * 0.55, $fn = 12);
}

module fa_cell(w, d, col) {                      // full adder: 2x XOR, AND, OR
    kinds = ["xor", "xor", "and", "or"];
    color(col * 0.8) translate([-w/2, -d/2, 0]) cube([w, d, cell_h * 0.5]);
    for (k = [0:3])
        color(col) translate([0, (k - 1.5) * d * 0.24, cell_h * 0.5])
            gate3d(kinds[k], w * 0.78, cell_h * 0.5);
}

module logic_cell(w, d, col) {                   // bit-slice of logic unit
    kinds = ["and", "or", "xor", "not"];
    color(col * 0.8) translate([-w/2, -d/2, 0]) cube([w, d, cell_h * 0.5]);
    for (k = [0:3])
        color(col) translate([0, (k - 1.5) * d * 0.24, cell_h * 0.5])
            gate3d(kinds[k], w * 0.78, cell_h * 0.5);
}

module mux_slice(w, d) {                         // 4:1 mux: trapezoid, inputs on top
    color(c_mux) {
        linear_extrude(height = cell_h * 0.8)
            polygon([[-w/2, d/2], [w/2, d/2], [w*0.3, -d/2], [-w*0.3, -d/2]]);
        for (k = [0:3])
            translate([-w*0.3 + k * w * 0.2, d/2 - 0.05, cell_h * 0.8]) cylinder(d = 0.04, h = 0.03, $fn = 8);
    }
    color(c_clk) translate([0, -d*0.3, cell_h * 0.8]) cylinder(d = w * 0.15, h = 0.03, $fn = 12);
}

module block_base(r, col, txt) {
    color(col * 0.45) translate([r[0], r[1], 0]) cube([r[2], r[3], blk_base_t]);
    if (show_labels)
        color([1, 1, 1]) translate([r[0] + 0.06, r[1] + 0.04, blk_base_t])
            linear_extrude(height = 0.02) text(txt, size = 0.13);
}

module cell_row(r, n, kind, col) {
    a = cell_area(r);
    for (i = [0:n - 1])
        translate([cell_x(r, n, i), a[1] + a[3]/2, blk_base_t]) {
            if      (kind == "ff")    ff_cell(a[2]/n * 0.82, a[3], col);
            else if (kind == "fa")    fa_cell(a[2]/n * 0.82, a[3], col);
            else                      logic_cell(a[2]/n * 0.82, a[3], col);
        }
}

module mux_row(r, n) {
    a = cell_area(r);
    for (i = [0:n - 1])
        translate([cell_x(r, n, i), a[1] + a[3]/2, blk_base_t]) mux_slice(a[2]/n * 0.8, a[3]);
}

module control_logic(r) {                        // standard-cell style array
    a = cell_area(r);
    nx = 10; ny = 7;
    cw = a[2] / nx; cd = a[3] / ny;
    for (i = [0:nx - 1]) for (j = [0:ny - 1]) if ((i * 5 + j * 3) % 7 != 0) {
        h = 0.05 + 0.035 * ((i * 7 + j * 13) % 4);
        color(c_ctrl[(i + j) % 2])
            translate([a[0] + (i + 0.5) * cw - cw * 0.4, a[1] + (j + 0.5) * cd - cd * 0.4, blk_base_t])
                cube([cw * 0.8, cd * 0.8, h]);
    }
}

module circuit_blocks() {
    translate([0, 0, die_surface_z]) {
        block_base(R_REGA,  c_reg,   "REG A");
        cell_row(R_REGA, 8, "ff", c_reg);

        block_base(R_REGB,  c_reg,   "REG B");
        cell_row(R_REGB, 8, "ff", c_reg);

        block_base(R_LOGIC, c_logic, "LOGIC UNIT");
        cell_row(R_LOGIC, 8, "logic", c_logic);

        block_base(R_ADD,   c_add,   "ADDER 8-BIT");
        cell_row(R_ADD, 8, "fa", c_add);

        block_base(R_MUX,   c_mux,   "MUX 4:1");
        mux_row(R_MUX, 8);

        block_base(R_ACC,   c_reg,   "ACCUMULATOR");
        cell_row(R_ACC, 8, "ff", c_reg);

        block_base(R_FLAG,  c_flag,  "FLAGS");
        cell_row(R_FLAG, 4, "ff", c_flag);

        block_base(R_CTRL,  c_ctrl[0], "CONTROL");
        control_logic(R_CTRL);
    }
}

// =====================================================================
//  INTERCONNECT  (metal traces + vias, 5 layers)
// =====================================================================
module trace(pts, l, w = trace_w) {
    color(cl(l))
    for (k = [0:len(pts) - 2])
        hull() {
            translate([pts[k][0]   - w/2, pts[k][1]   - w/2, zl(l)]) cube([w, w, trace_t]);
            translate([pts[k+1][0] - w/2, pts[k+1][1] - w/2, zl(l)]) cube([w, w, trace_t]);
        }
}

// contact post from the die surface up to layer l
module post(p, l, d = via_d) {
    color(cl(l)) translate([p[0], p[1], 0]) cylinder(d = d, h = zl(l) + trace_t, $fn = 12);
}

// via between layer l0 (lower) and l1 (upper)
module via(p, l0, l1, d = via_d) {
    color(cl(l1)) translate([p[0], p[1], zl(l0)])
        cylinder(d = d, h = zl(l1) + trace_t - zl(l0), $fn = 12);
}

// straight / polyline route with contact posts at both ends
module route(pts, l, w = trace_w) {
    vd = max(via_d, w * 1.3);
    trace(pts, l, w);
    post(pts[0], l, vd);
    post(pts[len(pts) - 1], l, vd);
}

// vertical - horizontal - vertical route (lv = vertical layer, lh = horizontal layer, lv > lh)
module dogleg(p0, p1, ym, lv, lh, w = trace_w) {
    vd = max(via_d, w * 1.3);
    trace([p0, [p0[0], ym]], lv, w);
    trace([[p0[0], ym], [p1[0], ym]], lh, w);
    trace([[p1[0], ym], p1], lv, w);
    via([p0[0], ym], lh, lv, vd);
    via([p1[0], ym], lh, lv, vd);
    post(p0, lv, vd);
    post(p1, lv, vd);
}

module interconnect() {
    translate([0, 0, die_surface_z]) {

        // ---- operand registers -> logic unit / adder (direct vertical buses, metal 2)
        for (i = [0:7]) {
            route([[cell_x(R_REGA, 8, i), 2.0], [cell_x(R_LOGIC, 8, i), 1.5]], 2, 0.03);
            route([[cell_x(R_REGB, 8, i), 2.0], [cell_x(R_ADD,   8, i), 1.5]], 2, 0.03);
        }
        // ---- cross-coupled operand buses: A -> adder, B -> logic (bus bars)
        dogleg([mid_x(R_REGA, 8, 6), 2.0], [mid_x(R_ADD,   8, 3), 1.5], 1.78, 2, 1, 0.08);
        dogleg([mid_x(R_REGB, 8, 1), 2.0], [mid_x(R_LOGIC, 8, 4), 1.5], 1.62, 2, 1, 0.08);

        // ---- logic unit / adder results -> multiplexer inputs
        for (i = [0:7]) {
            xm = cell_x(R_MUX, 8, i);
            dogleg([cell_x(R_LOGIC, 8, i), 0.5], [xm - 0.12, 0.0], 0.04  + 0.05 * i, 2, 1, 0.02);
            dogleg([cell_x(R_ADD,   8, i), 0.5], [xm + 0.12, 0.0], 0.065 + 0.05 * i, 4, 3, 0.02);
        }

        // ---- adder carry ripple chain (metal 3 over the adder cells)
        carry_y = 0.6;
        trace([for (i = [0:7]) [cell_x(R_ADD, 8, i), carry_y]], 3, 0.03);
        for (i = [0:7])
            color(cl(3)) translate([cell_x(R_ADD, 8, i), carry_y, blk_base_t + cell_h * 0.9])
                cylinder(d = 0.04, h = zl(3) + trace_t - (blk_base_t + cell_h * 0.9), $fn = 12);
        // carry-out -> carry flag
        route([[cell_x(R_ADD, 8, 7), carry_y], [3.15, carry_y], [3.15, -1.3], [0.65, -1.3], [0.65, -1.5]], 3, 0.03);

        // ---- multiplexer outputs -> accumulator
        for (i = [0:7])
            dogleg([cell_x(R_MUX, 8, i), R_MUX[1]], [cell_x(R_ACC, 8, i), R_ACC[1] + R_ACC[3]],
                   -1.04 - 0.05 * i, 2, 1, 0.02);

        // ---- accumulator feedback bus -> register A
        route([[-3.0, -2.25], [-3.3, -2.25], [-3.3, 2.5], [-3.0, 2.5]], 2, 0.08);

        // ---- control signals (metal 5, routed over the blocks)
        xl_b = mid_x(R_LOGIC, 8, 4);
        route([[1.3, -1.5], [1.3, 0.25], [xl_b, 0.25], [xl_b, 0.5]], 5, 0.05);   // opcode -> logic
        route([[1.6, -1.5], [1.6, 0.5]], 5, 0.05);                                // opcode -> adder
        route([[1.9, -1.5], [1.9, -1.0]], 5, 0.05);                               // select -> mux

        // ---- bond pads -> blocks
        for (j = [0:min(7, pins_per_side - 1)]) {
            pt = pad_xy(1, pins_per_side - 1 - j);              // top edge -> register A
            dogleg([pt[0], pt[1] - pad_size/2 - 0.02],
                   [cell_x(R_REGA, 8, j), R_REGA[1] + R_REGA[3]], 3.1 + 0.04 * j, 2, 1, 0.016);
            pb = pad_xy(3, j);                                  // bottom edge <- accumulator
            dogleg([pb[0], pb[1] + pad_size/2 + 0.02],
                   [cell_x(R_ACC, 8, j), R_ACC[1]], -3.1 - 0.04 * j, 2, 1, 0.016);
        }
        for (i = [1:3]) {                                       // right edge -> control block
            pr = pad_xy(0, i);
            route([[pr[0] - pad_size/2 - 0.02, pr[1]], [R_CTRL[0] + R_CTRL[2], pr[1]]], 2, 0.05);
        }
    }
}

// =====================================================================
//  ASSEMBLY
// =====================================================================
module model() {
    if (want("body")         && show_body)         package_body();
    if (want("seal")         && show_seal)         translate([0, 0, z_seal])   seal_ring();
    if (want("lid")          && show_lid)          translate([0, 0, z_lid])    lid();
    if (want("paddle")       && show_paddle)       translate([0, 0, z_paddle]) die_paddle();
    if (want("die")          && show_die)          translate([0, 0, z_die])    silicon_die();
    if (want("blocks")       && show_blocks)       translate([0, 0, z_die])    circuit_blocks();
    if (want("interconnect") && show_interconnect) translate([0, 0, z_die])    interconnect();
    if (want("wires")        && show_wires)        bond_wires();
    if (want("pins")         && show_pins)         translate([0, 0, z_pins])   lead_frame();
}

if (section_cut)
    difference() {
        model();
        translate([-100, -200, -50]) cube([200, 200, 200]);   // removes the front (-Y) half
    }
else
    model();
