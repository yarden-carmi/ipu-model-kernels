{% macro block(b, n) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    INC LR5 1 ; INC LR4 {{ [n - 3, 0] | max }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    DEC LR2 1 ;;
    {% if n > 2 %}
block{{ b }}:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR2 LR4 block{{ b }} ;;
    {% elif n == 2 %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ;;
    {% endif %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR2 1 ; INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ; DEC LR1 1 ; SET LR7 CR0 ;;
width_loop:
    SET LR5 CR0 ;;
    {% for b in range((in0_d1 + 127) // 128) %}
    {{ block(b, [128, in0_d1 - b * 128] | min) }}
    {% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.width }} width_loop ;;
    HALT ;;
