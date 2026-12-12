    SET LR6 CR0 ; SUB LR7 LR0 CR1 ; SET LR8 CR0 ;;
batch:
    SET LR5 LR6 ; SET LR9 CR0 ;;
channel:
    SET LR1 LR5 ; SET LR10 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% macro row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 {% if prefetch %}; ADD LR1 LR1 {{ cr.step }} ; INC LR10 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR10 {{ cr.spatial_fast }} spatial{% endif %} ;;
{% endmacro %}
{% if out0_d2 > 1 %}
spatial:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
    INC LR5 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.channel_limit }} channel ;;
    ADD LR6 LR6 {{ cr.batch_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batch_limit }} batch ;;
    HALT ;;
