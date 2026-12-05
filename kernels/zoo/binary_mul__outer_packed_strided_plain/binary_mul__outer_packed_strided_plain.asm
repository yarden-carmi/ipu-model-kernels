{% macro affine(first, more) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; INC LR10 1{% if first %} ; LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %} ; LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2{% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD{% if more %} ; LD.MULT R0 LR10 {{ cr.in0 }}{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11{% if not more %} ; INC LR6 1 ; BLT.S LR6 LR14 channel{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR11 CR0 ; SET LR10 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; DEC LR11 1 ;;
    INC LR2 128 ; SET LR14 {{ cr.in0_d2 }} ;;
    DEC LR14 1 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% for row in range(channel_rows) %}
    {{ affine(row == 0, row + 1 < channel_rows) }}
{% endfor %}
    HALT ;;
