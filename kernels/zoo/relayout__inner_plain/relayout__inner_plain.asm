{# Gather each channel from its input plane into the packed output row. #}
{% macro row(label, count, ds, n) %}
    SET LR7 CR0 {% if n > 32 %}; SET LR10 CR1{% endif %} ;;
    DEC LR7 1 ;;
{% if n <= 32 %}
{% for r in range(n) %}
    SET LR6 LR8 ;;
    LD.MULT R0 LR6 {{cr.in0}} ;;
{% for c in range(in0_d0) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 {% if not loop.last %}; ADD LR6 LR6 {{cr.plane}} ; LD.MULT R0 LR6 {{cr.in0}}{% else %}; ADD LR8 LR8 {{cr.chunks}}{% endif %} ;;
{% endfor %}
{% endfor %}
{% else %}
{{ label }}:
    SET LR6 LR8 ;;
    LD.MULT R0 LR6 {{cr.in0}} ;;
{% for c in range(in0_d0) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 {% if not loop.last %}; ADD LR6 LR6 {{cr.plane}} ; LD.MULT R0 LR6 {{cr.in0}}{% else %}; ADD LR8 LR8 {{cr.chunks}}{% endif %} ;;
{% endfor %}
    INC LR10 1 ; BLT.S LR10 {{count}} {{label}} ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; DEC LR1 1 ;;
pixel:
    SET LR8 LR3 ; SET LR11 CR1 ;;
{% if in0_d1 // (128 // in0_d0) > 0 %}
rows:
    {{ row('gather_full', cr.per_row, cr.full, 128 // in0_d0) }}
    INC LR11 1 ; BLT.S LR11 {{cr.rows}} rows ;;
{% endif %}
{% if in0_d1 % (128 // in0_d0) > 0 %}
    {{ row('gather_tail', cr.rem, cr.tail, in0_d1 % (128 // in0_d0)) }}
{% endif %}
{% for i in range(((in0_d1 + 63) // 64) * ((in0_d0 * 64 + 127) // 128) - ((in0_d1 * in0_d0 + 127) // 128)) %}
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endfor %}
    INC.MODP2 LR4 CR1 7 ; INC LR9 1 ;;
    BNE LR4 CR0 next_pixel ;;
    INC LR3 1 ;;
next_pixel:
    BLT.S LR9 {{cr.pixels}} pixel ;;
    HALT ;;
