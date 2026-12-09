{% set chunks = (out0_d2 + 63) // 64 %}
{% macro row(ds, next, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if next %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if branch %}; BLT.S LR1 LR9 row {% endif %} ;;
{% endmacro %}
    DEC LR2 1 ; DEC LR9 {{ chunks + 1 }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
{% for i in range(chunks) %}
    {{ row(cr.tail if i == chunks - 1 else cr.active, true, i == chunks - 1) }}
{% endfor %}
{% for i in range(chunks) %}
    {{ row(cr.tail if i == chunks - 1 else cr.active, i < chunks - 1) }}
{% endfor %}
    HALT ;;
