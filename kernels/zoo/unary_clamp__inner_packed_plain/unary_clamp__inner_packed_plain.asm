{% macro compute(ds, branch=false) %}
    MULT.EE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 {% if branch %}; INC LR6 1 ; BLT.S LR6 LR11 group {% endif %} ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ; SET LR5 {{ cr.slot }} ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
{% set nrows = (4 * in0_d3 + 127) // 128 %}
    SET LR4 CR0 ;;
plane:
{% if in0_d2 > 4 %}
    SET LR6 CR0 ;;
group:
{% for i in range(nrows) %}
    {{ compute(cr.packed_tail if loop.last else cr.full, loop.last) }}
{% endfor %}
{% endif %}
{% for i in range(nrows) %}
{% if i * 128 >= ((in0_d2 - 1) % 4 + 1) * in0_d3 %}{{ compute(cr.zero) }}
{% elif (i + 1) * 128 >= ((in0_d2 - 1) % 4 + 1) * in0_d3 %}{{ compute(cr.single_tail) }}
{% else %}{{ compute(cr.full) }}{% endif %}
{% endfor %}
    INC LR4 1 ; BLT.S LR4 LR12 plane ;;
    HALT ;;
