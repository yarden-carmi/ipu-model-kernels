{% macro row(ds, prefetch=true) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if prefetch %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.weight }} ; SET LR3 {{ cr.pitch }} ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; DEC LR3 1 ;;
{% if in0_d0 * ((in0_d1 + 127) // 128) == 1 %}
    {{ row(cr.tail, false) }}
{% else %}
loop:
    BEQ LR2 LR3 tail ;;
    {{ row(cr.full) }}
    B loop ;;
tail:
    {{ row(cr.tail) }}
    ADD LR3 LR3 {{ cr.pitch }} ; BLE.S LR2 {{ cr.last }} loop ;;
{% endif %}
    HALT ;;
