{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; DEC LR1 1 ;;
    {{ offset('LR2', -padding) }}
outer_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
outer_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; SET LR6 LR2 ;;
{% for ky in range(kh) %}
    SET LR7 LR3 ;;
{% for kx in range(kw) %}
    BLT.S LR6 CR0 skip_{{b}}_{{ky}}_{{kx}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}}_{{ky}}_{{kx}} ;;
    BLT.S LR7 CR0 skip_{{b}}_{{ky}}_{{kx}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}}_{{ky}}_{{kx}} ;;
    SET LR9 LR7 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}_{{ky}}_{{kx}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR6 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; {{ offset('LR9', in0_d3) }}
    MULT.RC.VE LR14 LR6 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}}_{{ky}}_{{kx}} ;;
    B next_{{b}}_{{ky}}_{{kx}} ;;
skip_{{b}}_{{ky}}_{{kx}}:
    {{ offset('LR5', 2 * in0_d1) }}
next_{{b}}_{{ky}}_{{kx}}:
    INC LR7 1 ;;
{% endfor %}
    INC LR6 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}
    SET LR15 CR0 ;;
    {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 outer_x ;;
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;;
    {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 outer_y ;;
    HALT ;;
