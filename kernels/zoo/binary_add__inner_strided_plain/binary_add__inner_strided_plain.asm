{% macro copy_row(next) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 {{ next }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    DEC LR4 1 ; DEC LR8 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in2 }} LR0 ;;
{% if in2_d2 > 0 %}
copy:
    {{ copy_row('; INC LR2 1 ; BLT.S LR2 ' ~ cr.rows510 ~ ' copy_next') }}
head_done:
    INC LR4 1 ;;
    SUB LR1 LR1 {{ cr.jump }} ; SET LR2 CR0 ; INC LR6 1 ; LD.MULT.CYCLIC LR1 {{ cr.in2 }} LR0 ; BLT.S LR6 LR14 copy ;;
{% endif %}
    SET LR1 CR0 ; SET LR4 {{ cr.copy_limit }} ; SET LR6 CR0 ;;
    INC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR4 1 ;;
    SUB LR4 LR4 {{ cr.step }} ;;
add_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR4 LR4 {{ cr.step }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR6 1 ; BLT.S LR6 LR14 add_loop ;;
    HALT ;;
{% if in2_d2 > 0 %}
copy_next:
    ADD LR1 LR1 {{ cr.step6 }} ; LD.MULT.CYCLIC LR1 {{ cr.in2 }} LR0 ; B copy ;;
    INC LR4 0 ;;
{% endif %}
