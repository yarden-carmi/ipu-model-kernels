{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set pack = [1, 128 // in0_d2] | max %}
{% set pitch = ((in0_d3 + pack - 1) // pack) * ((in0_d2 * pack + 127) // 128) %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(b) %}
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
    SET LR9 CR0 ; SET LR15 LR7 ;;
{% if in0_d3 > pack %}
divide_{{b}}:
    BLT.S LR15 LR12 divided_{{b}} ;;
    DEC LR15 {{ pack }} ; INC LR9 {{ (in0_d2 * pack + 127) // 128 }} ; B divide_{{b}} ;;
divided_{{b}}:
{% endif %}
    SET LR8 CR0 ;;
lane_loop_{{b}}:
    BEQ LR15 CR0 lane_done_{{b}} ;;
    {{ offset('LR8', in0_d2) }}
    DEC LR15 1 ; B lane_loop_{{b}} ;;
lane_done_{{b}}:
    ADD LR15 LR8 LR6 ;;
{% if in0_d2 > 128 %}
    BLT.S LR15 LR4 lane_small_{{b}} ;;
    DEC LR15 128 ; INC LR9 1 ;;
lane_small_{{b}}:
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; SET LR8 CR0 ;;
ic_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR9 {{ pitch }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}} ;;
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', 2 * in0_d1) }}
tap_end_{{b}}:
{% endmacro %}
{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; SET LR6 LR2 ;;
    SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR13 CR0 ;;
kx_{{b}}:
    {{ tap(b) }}
    INC LR7 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    {{ offset('LR2', -padding) }}
out_y:
    SET LR3 CR0 ;;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    {{ block(b) }}
{% endfor %}
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.xend }} out_x ;;
    INC LR2 {{ stride }} ; BLT.S LR2 LR10 out_y ;;
    HALT ;;
