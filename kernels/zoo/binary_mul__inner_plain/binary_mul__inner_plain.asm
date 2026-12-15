{% set chunks = (in0_d3 + 127) // 128 %}
{% set total = in0_d0 * in0_d1 * in0_d2 * chunks %}
{% if broadcast == 'scalar' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if total > 1 %}
scalar_loop:
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR1 {{ cr.scalar_limit }} scalar_loop ;;
{% endif %}
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.weights }} ;;
{% if total > 1 %}
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d3 % 128 == 0 %}{{ cr.ds_full }}{% else %}{{ cr.tail }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.weights }} ; BLT.S LR2 {{ cr.body_limit }} loop ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d3 % 128 == 0 %}{{ cr.ds_full }}{% else %}{{ cr.tail }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
{% endif %}
