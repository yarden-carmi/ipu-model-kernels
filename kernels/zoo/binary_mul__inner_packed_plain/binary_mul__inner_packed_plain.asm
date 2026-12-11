{% if out0_d1 == 4 and out0_d3 == 64 and out0_d0 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; DEC LR2 1 ; SET LR3 {{ cr.penultimate }} ;;
    ADD LR4 LR3 {{ cr.out0_d2 }} ; SET LR8 CR1 ;;
    ADD LR5 LR4 {{ cr.out0_d2 }} ; ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
fast_row:
{% macro row(cur, next, branch) %}
    MULT.RC.VV LR0 {{ cur }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    MULT.RC.VV LR8 {{ cur }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 {{ cur }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR6 1 ; LD.MULT {{ next }} LR6 {{ cr.in1 }} ;;
    MULT.RC.VV LR8 {{ cur }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% if branch %}; BLT.S LR6 {{ cr.out0_d2 }} fast_row {% endif %};;
{% endmacro %}
    {{ row('R0', 'R1', false) }}
    {{ row('R1', 'R0', true) }}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SUB LR2 LR2 CR1 ;;
batch:
    SET LR4 CR0 ; SET LR9 LR1 ;;
head:
    SET LR5 LR1 ; SET LR6 CR0 ; SET LR7 LR4 ;;
    {% if out0_d3 == 64 %}
    SET LR8 LR4 ;; INC.MODP2 LR8 CR0 1 ;;
    ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;; ADD LR8 LR8 LR8 ;;
    {% else %}
    SET LR8 CR0 ;;
    {% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    {% if out0_d2 > 1 %}
row:
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR6 1 ; ADD LR5 LR5 {{ cr.chunks }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ; BLT.S LR6 {{ cr.penultimate }} row ;;
    {% endif %}
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    INC LR4 1 ;
    {% if out0_d3 == 64 %}
    INC.MODP2 LR7 CR0 1 ;; BEQ LR7 CR0 next_head ;; INC LR1 1 ;;
    {% else %}
    INC LR1 2 ;;
    {% endif %}
next_head:
    BLT.S LR4 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR9 {{ cr.batch_stride }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d0 }} batch ;;
    HALT ;;
{% endif %}
