{# Duplicate the two denominator lanes into the even and odd lanes of R_ACC. #}
{% macro broadcast(col) %}
    SET LR10 {{ cr.dst0 }} ; SET LR11 LR14 ; SET LR6 CR{{ col }} ;;
{% for i in range(8) %}
    {% if i or col %} ADDBI LRD10 {{ 16 if i else 1 }} ; {% endif %} MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if col and loop.last %}; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro product(mask, load_next=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR5 LR2 ; INC LR2 1 {% if load_next %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {{ broadcast(0) }}
    {{ broadcast(1) }}
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% set chunks = (out0_d2 + 63) // 64 %}
{% if out0_d0 * out0_d1 > 1 %}
group:
{% endif %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full, true) }}
{% endfor %}
    {{ product(cr.tail) }}
{% if out0_d0 * out0_d1 > 1 %}
    BGE.S LR2 {{ cr.rows }} done ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B group ;;
{% endif %}
done:
    HALT ;;
