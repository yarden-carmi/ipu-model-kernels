{% macro row(ds, preloaded=false, preload_next=false) %}
{% if not preloaded %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if preload_next %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% set n = out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) %}
{% if n <= 32 %}
{% for i in range(n) %}
    {{ row(cr.tail if i % ((out0_d2 + 127) // 128) == ((out0_d2 + 127) // 128) - 1 else cr.full, not loop.first, not loop.last) }}
{% endfor %}
{% else %}
loop:
    {{ row(cr.full) }}
    INC LR1 1 ; BLT.S LR1 {{ cr.penultimate }} loop ;;
    {{ row(cr.tail) }}
{% endif %}
    HALT ;;
