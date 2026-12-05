{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (cin + 127) // 128 %}
{% set pack = [4, 128 // out0_d3] | min %}
{% set pitch = out0_d3 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR14 CR0 ;;
    {{ offset('LR14', -padding * (in0_d3 + 1) * ib) }}
group_y:
    SET LR8 LR10 ;;
    LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR12 CR0 ; SET LR3 CR0 ;;
packed_y:
    BGE.S LR1 {{ cr.out0_d2 }} store ;;
    SET LR2 CR0 ; SET LR4 LR14 ;;
pixel:
    SET LR8 LR10 ; SET LR5 LR1 ;;
    INC LR8 1 ;;
    {% if stride == 2 %}ADD LR5 LR5 LR1 ;;{% endif %}
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
    SET LR6 LR2 ; SET LR7 LR4 ;;
    {% if stride == 2 %}ADD LR6 LR6 LR2 ;;{% endif %}
    {% if padding %}DEC LR6 {{ padding }} ;;{% endif %}
{% for ky in range(kh) %}
{% for kx in range(kw) %}
    BLT.S LR5 CR0 skip_{{ky}}_{{kx}} ;;
    BGE.S LR5 {{ cr.in0_d2 }} skip_{{ky}}_{{kx}} ;;
    BLT.S LR6 CR0 skip_{{ky}}_{{kx}} ;;
    BGE.S LR6 {{ cr.in0_d3 }} skip_{{ky}}_{{kx}} ;;
{% for b in range(ib) %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.weights }} ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR3 {{ full }} ; LD.MULT R0 LR8 {{ cr.weights }} ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR3 {{ full }} {% if not loop.last %}; INC LR7 1 {% endif %};;
{% endfor %}
    B next_{{ky}}_{{kx}} ;;
skip_{{ky}}_{{kx}}:
    INC LR8 {{ 2 * ib }} ;;
    {{ offset('LR7', ib - 1) }}
next_{{ky}}_{{kx}}:
    INC LR6 1 ;;
    {{ offset('LR7', ib if ib == 1 else 1) }}
{% endfor %}
    INC LR5 1 ;;
    {{ offset('LR6', -kw) }}
    {{ offset('LR7', (in0_d3 - kw) * ib) }}
{% endfor %}
    INC LR2 1 ; INC LR3 1 ;;
    {{ offset('LR4', stride * ib) }}
    BLT.S LR2 {{ cr.out0_d3 }} pixel ;;
    {{ offset('LR3', pitch - out0_d3) }}
    INC LR1 1 ; INC LR12 1 ;;
    {{ offset('LR14', stride * in0_d3 * ib) }}
    {% if pack > 1 %}BLT.S LR12 {{ cr.pack }} packed_y ;;{% endif %}
store:
    BGE.S LR1 {{ cr.out0_d2 }} last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; B group_y ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.mask }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
    INC LR13 1 ; ADD LR10 LR10 {{ cr.wstep }} ;;
    BLT.S LR13 {{ cr.cout }} channel ;;
    HALT ;;
