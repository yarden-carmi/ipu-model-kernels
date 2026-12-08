{% macro compute(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ; SET LR5 {{ cr.slot }} ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
{% for g in range((in0_d2 + [1, 256 // in0_d3] | max - 1) // ([1, 256 // in0_d3] | max)) %}
{% set n = [([1, 256 // in0_d3] | max), in0_d2 - g * ([1, 256 // in0_d3] | max)] | min %}
{% for r in range((in0_d3 * ([1, 256 // in0_d3] | max) + 127) // 128) %}
{% if r * 128 < n * in0_d3 %}
    {{ compute(cr.full if (r + 1) * 128 <= n * in0_d3 else (cr.active if n == ([1, 256 // in0_d3] | max) else cr.last_active)) }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 {% if not (g == (in0_d2 + [1, 256 // in0_d3] | max - 1) // ([1, 256 // in0_d3] | max) - 1 and r == (in0_d3 * ([1, 256 // in0_d3] | max) + 127) // 128 - 1) %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 {% endif %};;
{% endif %}
{% endfor %}
{% endfor %}
    HALT ;;
