{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro channel(i) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR12 LR12 {{ cr.plane }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 {% if i + 1 < in0_d1 %}; LD.MULT R0 LR12 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR15 128 ; INC LR14 {{ kw }} ;;
class_loop:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; ADD LR5 LR5 {{ cr.blocksize }} ;;
    BLT.S LR4 {{ cr.blocks }} class_loop ;;
    SET LR1 CR0 ; SET LR6 CR0 ;;
oy:
    SET LR2 CR0 ; SET LR7 CR0 ;;
ox:
    SET LR4 CR0 ; SET LR5 CR0 ;;
block:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; SET LR8 CR0 ; SET LR9 LR1 ;;
ky:
{% if in0_d1 <= 32 %}
    SET LR12 LR9 ; SET LR13 LR2 ;;
    BLT.S LR13 LR15 row_ready ;;
    DEC LR13 128 ; INC LR12 1 ;;
row_ready:
    SET LR11 CR0 ;;
fast_channels:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR13 LR2 ;;
    BLT.S LR13 LR15 channel_ready ;;
    DEC LR13 128 ;;
channel_ready:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR12 LR12 {{ cr.plane }} ; DEC LR13 1 ;;
{% for x in range(32) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR5 1 {% if not loop.last %}; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% endif %};;
{% endfor %}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.in0_d1 }} fast_channels ;;
{% else %}
    SET LR10 CR0 ;;
kx:
    ADD LR13 LR2 LR10 ; SET LR12 LR9 ;;
    BLT.S LR13 LR15 lane_ready ;;
    DEC LR13 128 ; INC LR12 1 ;;
lane_ready:
{% if in0_d1 <= 32 %}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% for i in range(in0_d1) %}{{ channel(i) }}{% endfor %}
{% else %}
    SET LR11 CR0 ;;
channels:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR12 LR12 {{ cr.plane }} ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; BLT.S LR11 {{ cr.in0_d1 }} channels ;;
{% endif %}
    INC LR10 1 ;;
    BLT.S LR10 LR14 kx ;;
{% endif %}
    ADD LR9 LR9 {{ cr.rowwidth }} ; INC LR8 1 ;;
    BLT.S LR8 LR14 ky ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.blocks }} block ;;
    INC LR2 {{ stride }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.ow }} ox ;;
    ADD LR1 LR1 {{ cr.ystep }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.oh }} oy ;;
    HALT ;;
