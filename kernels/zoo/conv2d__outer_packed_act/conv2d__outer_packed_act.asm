{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set pack = [1, 128 // in0_d2] | max %}
{% set fastdiv = pack == 2 and stride == 1 and padding == 1 and kw == 3 %}
{% set chunks = (in0_d3 + pack - 1) // pack %}
{% set tiles = (in0_d2 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * chunks) }}
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
{% if fastdiv %}
    SET LR4 CR0 ; SET LR12 CR0 ;;
{% endif %}
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR6 LR2 ; SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR13 CR0 ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
{% if fastdiv %}
    SET LR9 LR4 ; SET LR15 LR6 ; ADD LR8 LR12 LR13 ;;
    DEC LR8 1 ;;
    BGE.S LR8 CR0 div_nonnegative_{{b}} ;;
    DEC LR9 1 ; INC LR8 2 ;;
div_nonnegative_{{b}}:
    SET LR0 CR0 ;; INC LR0 2 ;;
    BLT.S LR8 LR0 div_ready_{{b}} ;;
    INC LR9 1 ; DEC LR8 2 ;;
div_ready_{{b}}:
{% elif tiles > 1 %}
    ADD LR9 LR7 LR7 ; SET LR15 LR6 ; SET LR8 CR0 ;;
    SET LR0 CR0 ;; INC LR0 128 ;;
    BLT.S LR15 LR0 div_tiled_ready_{{b}} ;;
    DEC LR15 128 ; INC LR9 1 ;;
div_tiled_ready_{{b}}:
    NOP ;;
{% else %}
    SET LR9 CR0 ; SET LR15 LR6 ; SET LR8 LR7 ;;
{% for bit in range(7, -1, -1) %}
{% if pack * (2 ** bit) < in0_d3 %}
    SET LR0 CR0 ;; {{ offset('LR0', pack * (2 ** bit)) }}
    BLT.S LR8 LR0 div_skip_{{b}}_{{bit}} ;;
    DEC LR8 {{pack * (2 ** bit)}} ; INC LR9 {{2 ** bit}} ;;
div_skip_{{b}}_{{bit}}:
{% endif %}
{% endfor %}
{% endif %}
{% for n in range(1,pack) %}
    BEQ LR8 CR0 lane_{{b}} ;;
    {{ offset('LR15', in0_d2) }}
    DEC LR8 1 ;;
{% endfor %}
lane_{{b}}:
{% if pack == 1 %}
    NOP ;;
{% endif %}
    SET LR0 CR0 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; {{ offset('LR9', chunks * tiles) }}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}} ;;
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', 2 * in0_d1) }}
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}
{% if fastdiv %}
    INC LR12 1 ;;
    SET LR15 CR0 ;; INC LR15 2 ;;
    BLT.S LR12 LR15 x_pack_ready ;;
    SET LR12 CR0 ; INC LR4 1 ;;
x_pack_ready:
{% endif %}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
{% if not fastdiv %}
    {{ offset('LR12', stride * chunks) }}
{% endif %}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    HALT ;;
