{% set H = in0_d2 %}
{% set W = in0_d3 %}
{% set P = [H, 128 // W] | min %}
{% set Q = [H, 9] | min %}
{% set G = (H + P - 1) // P %}
{% set OR = ((Q * W + 255) // 256) * 2 %}
{% if H <= P and H <= Q %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ;;
fast_plane:
    LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.lasttail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.lasttail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% for r in range(OR - 1) %}
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endfor %}
    INC LR8 1 ; BLT.S LR8 LR14 fast_plane ;;
    HALT ;;
{% else %}
{% set state = namespace(row = -1) %}
{% macro segment(g, r, y, lo, hi) %}
{% set ir = y // P %}
{% if state.row != ir %}
    SET LR7 LR2 ;;
{% if ir %}    INC LR7 {{ir}} ;;{% endif %}
    LD.MULT R0 LR7 {{cr.in0}} ;;
{% set state.row = ir %}
{% endif %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ; DEC LR5 1 ;;
{% set src = (y % P) * W + lo - (y - g * Q) * W %}
{% set dst = lo - r * 128 %}
{% if src %}    INC LR4 {{src}} ;;{% endif %}
{% if dst %}    INC LR5 {{dst}} ;;{% endif %}
{% set n = hi - lo %}
{% if n <= 32 %}
{% for i in range(n) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ;;
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
{% if src + n - 2 %}    INC LR6 {{src + n - 2}} ;;{% endif %}
s_{{g}}_{{r}}_{{y}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ; BLT.S LR4 LR6 s_{{g}}_{{r}}_{{y}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR8 CR0 ;;
plane:
{% for g in range((H + Q - 1) // Q) %}
{% set count = [Q, H - g * Q] | min %}
{% for r in range(OR) %}
{% set start = r * 128 %}
{% set end = [start + 128, count * W] | min %}
{% if start < end %}
{% for j in range(count) %}
{% set lo = [start, j * W] | max %}
{% set hi = [end, (j + 1) * W] | min %}
{% if lo < hi %}{{segment(g, r, g * Q + j, lo, hi)}}{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{cr.full if end - start == 128 else (cr.lasttail if g == (H + Q - 1) // Q - 1 else cr.outtail)}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
    INC LR2 {{G}} ; INC LR8 1 ; BLT.S LR8 LR14 plane ;;
    HALT ;;
{% endif %}
