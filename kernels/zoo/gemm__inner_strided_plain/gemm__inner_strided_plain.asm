{# The merge view reads contiguous storage, so each output row consumes successive input rows.
   in1 rows: (b, m, t). out0 rows: (m, b, t): the output rows are visited m-outer, b-inner so the
   stores run in order. The in0 and in1 pointers step by their own strides at each row. #}
{% set tiles = (s0_n + 127) // 128 %}
{% set H = in0_d1 %}
{% set M = in0_d2 %}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro integer(reg, value) %}
    SET {{reg}} CR0 ;;
{% for shift in [24,16,8,0] %}
{% if value // (2 ** (shift+8)) %}
{% for bit in range(8) %}
    ADD {{reg}} {{reg}} {{reg}} ;;
{% endfor %}
{% endif %}
{% if (value // (2 ** shift)) % 256 %}
    INC {{reg}} {{(value // (2 ** shift)) % 256}} ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR10 {{cr.rows}} ;;
    DEC LR11 1 ;;
{{ integer('LR9', in0_d0) }}
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
    {{loadw()}} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{loadw()}} ; SET LR2 LR8 ; SET LR7 {{cr.heads}} ;;
head:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 {{cr.minusone}} ;;
{% if in0_d3 == 64 %}
{% for i in range(31) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ;;
{% endfor %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; ADD LR2 LR2 CR1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; DEC LR7 1 ; BNE LR7 CR1 head ;;
{% else %}
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BLT.S LR3 {{cr.last_lane}} lane ;;
    ADD LR2 LR2 CR1 ; DEC LR7 1 ; BNE LR7 CR1 head ;;
{% endif %}
    LD.MULT R0 LR11 {{cr.in1}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR6 1 ;;
    BEQ LR6 CR0 last ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; DEC LR9 1 ;;
    BEQ LR9 CR0 b_wrap ;;
{{ integer('LR15', H * M) }}
    ADD LR8 LR8 LR15 ;;
{{ integer('LR15', (M - 1) * tiles) }}
    ADD LR11 LR11 LR15 ; B row_end ;;
b_wrap:
{{ integer('LR9', in0_d0) }}
{% set d8 = ((s0_k + in0_d3 - 1) // in0_d3) - (in0_d0 - 1) * H * M %}
{% set d11 = (in0_d0 - 1) * M * tiles %}
{% if d8 >= 0 %}
{{ integer('LR15', d8) }}
    ADD LR8 LR8 LR15 ;;
{% else %}
{{ integer('LR15', -d8) }}
    SUB LR8 LR8 LR15 ;;
{% endif %}
{{ integer('LR15', d11) }}
    SUB LR11 LR11 LR15 ;;
row_end:
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
