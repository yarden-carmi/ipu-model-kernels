{% macro row(ds) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR6 {{ cr.in0 }} ;;
    MULT.VE LR7 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; INC LR6 1 ;;
{% endmacro %}

    INC LR6 1 ;;
item:
{% for b in range(11) %}
    {{ row('CR15.L') }}
{% endfor %}
tail:
    LD.MULT R0 LR5 {{ cr.in0 }} ; BEQ LR1 {{ cr.last }} nor1 ;;
    LD.MULT R1 LR6 {{ cr.in0 }} ;;
tb:
    MULT.VE LR7 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; INC LR6 1 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
    ADD LR7 LR7 {{ cr.step }} ;;
    BLT.S LR7 {{ cr.c128 }} cont ;;
    SUB LR7 LR7 {{ cr.c128 }} ; INC LR5 1 ; INC LR6 1 ;;
cont:
    BLT.S LR1 {{ cr.rows }} item ;;
    HALT ;;
nor1:
    B tb ;;
