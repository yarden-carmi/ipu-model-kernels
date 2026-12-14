{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; ADD LR2 LR2 {{ cr.channels }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR5 LR1 ; INC LR1 1{% if prefetch %} ; INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR4 {{ cr.pixel_loop_end }} pixel{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
batch:
    SET LR7 CR0 ;;
channel:
    SET LR2 LR3 ; SET LR4 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if out0_d2 > 1 %}
pixel:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
    INC LR3 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.channel_end }} channel ;;
    ADD LR3 LR3 {{ cr.batch_skip }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batch_end }} batch ;;
    HALT ;;
