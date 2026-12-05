{% macro row(ds, first, prefetch) %}
{% if first %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.in1 }} ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR4 1 ; INC LR5 1{% if prefetch %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    INC LR2 128 ; DEC LR5 1 ;;
channel:
    SUB LR7 LR7 LR7 ;;
    BEQ LR7 {{ cr.full }} last ;;
loop:
    {{ row(cr.tail, true, true) }}
    {{ row(cr.fulltail, false, false) }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.full }} loop ;;
last:
    {{ row(cr.tail0, true, true) }}
    {{ row(cr.tail1, false, false) }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.channels }} channel ;;
    HALT ;;
