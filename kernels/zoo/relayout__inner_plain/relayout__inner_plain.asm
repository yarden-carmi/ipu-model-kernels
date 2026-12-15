{# Gather each output row from the corresponding unpacked input rows. #}
{% macro group(label, count, tail) %}
{% set width = in0_d3 %}
{% set total = count * width %}
{% set rows = (([in0_d2,14]|min) * width + 1023) // 1024 * 8 %}
{% for r in range(rows) %}
{% set start = r * 128 %}
{% set end = [start + 128, total] | min %}
{% if start < end %}
{% for y in range(count) %}
{% set lo = [start, y * width] | max %}
{% set hi = [end, (y + 1) * width] | min %}
{% if lo < hi %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ; DEC LR5 1 ;;
{% if lo - y * width %}    INC LR4 {{lo - y * width}} ;;{% endif %}
{% if lo - start %}    INC LR5 {{lo - start}} ;;{% endif %}
{% if hi - lo <= 32 %}
{% for i in range(hi - lo) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ;;
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
{% if hi - y * width > 3 %}    INC LR6 {{hi - y * width - 3}} ;;{% elif hi - y * width == 2 %}    DEC LR6 1 ;;{% endif %}
{{label}}_{{r}}_{{y}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ; BLT.S LR4 LR6 {{label}}_{{r}}_{{y}} ;;
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ;;
{% endif %}
{% if hi == (y + 1) * width %}    INC LR2 1 ;;{% endif %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{cr.full if end-start == 128 else tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; DEC LR1 1 ;;
plane:
    SET LR9 CR0 ;;
{% set p = [in0_d2, 14] | min %}
{% if in0_d2 > p %}
group_loop:
    {{group('fullgroup', p, cr.tail)}}
    INC LR9 1 ; BLT.S LR9 LR13 group_loop ;;
{% endif %}
    {{group('lastgroup', (in0_d2 - 1) % p + 1, cr.lasttail)}}
    INC LR8 1 ; BLT.S LR8 LR14 plane ;;
    HALT ;;
