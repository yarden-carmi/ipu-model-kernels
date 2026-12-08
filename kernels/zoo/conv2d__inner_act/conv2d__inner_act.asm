{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set compact = cin == 128 and cout == 128 and stride == 1 and kh == 3 and kw == 3 and padding == 1 and groups == 1 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro fast_loop(tag, left, right) %}
fast_ic_{{tag}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% for reg, enabled in [('LR15', left), ('LR7', true), ('LR13', right)] %}
{% if enabled %}
    MULT.RC.VE LR14 {{ reg }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 {% if loop.last %}; INC LR9 {{ in0_d2 }} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} fast_ic_{{tag}}{% endif %} ;;
{% else %}
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 {% if loop.last %}; INC LR9 {{ in0_d2 }} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} fast_ic_{{tag}}{% endif %} ;;
{% endif %}
{% endfor %}
    B fast_tap_end ;;
{% endmacro %}
{% if compact and in0_d3 < 128 and in0_d2 < 256 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; DEC LR2 1 ;;
    DEC LR12 1 ;;
fast_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
fast_x:
    SET LR5 CR0 ; SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR15 LR3 ; SET LR7 LR3 ; SET LR13 LR3 ;;
    DEC LR15 1 ; INC LR13 1 ; BNE LR3 CR0 fast_left_ok ;;
    SET LR15 {{ cr.v10 }} ;;
fast_left_ok:
    BLT.S LR13 {{ cr.v10 }} fast_right_ok ;;
    SET LR13 {{ cr.v10 }} ;;
fast_right_ok:
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
fast_ky:
    BLT.S LR6 CR0 fast_skip ;;
    BGE.S LR6 {{ cr.v9 }} fast_skip ;;
    SET LR9 LR4 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BEQ LR3 CR0 fast_ic_left ;;
    BGE.S LR13 {{ cr.v10 }} fast_ic_right ;;
    {{ fast_loop('mid', true, true) }}
    {{ fast_loop('left', false, true) }}
    {{ fast_loop('right', true, false) }}
fast_skip:
    {{ offset('LR5', 3 * in0_d1) }}
fast_tap_end:
    INC LR6 1 ; INC LR11 1 ; INC LR4 1 ; BLT.S LR11 {{ cr.v11 }} fast_ky ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; INC LR10 1 ;;
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 fast_x ;;
    INC LR12 1 ; INC LR2 1 ; SET LR15 CR0 ;;
    {{ offset('LR15', out0_d2 - padding) }}
    BLT.S LR2 LR15 fast_y ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * chunks) }}
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR13 CR0 ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
    SET LR9 LR4 ; SET LR15 LR7 ; SET LR8 CR0 ;;
{% if chunks > 1 %}
    SET LR0 CR0 ;; INC LR0 128 ;;
    BLT.S LR15 LR0 lane_{{b}} ;;
    DEC LR15 128 ; INC LR9 1 ;;
lane_{{b}}:
    SET LR0 CR0 ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% if compact %}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; {{ offset('LR9', in0_d2 * chunks) }}
    INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}} ;;
{% else %}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; {{ offset('LR9', in0_d2 * chunks) }}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}} ;;
{% endif %}
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', (1 if compact else 2) * in0_d1) }}
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', chunks) }}
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
    {{ offset('LR12', stride * chunks) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    HALT ;;
{% endif %}
