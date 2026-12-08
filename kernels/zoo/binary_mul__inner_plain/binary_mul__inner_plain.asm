{% macro product() %}
{% if in0_d3 == 2 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;
{% elif in0_d3 != 32 %}
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SUB LR2 LR0 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d3 % 128 == 0 or in0_d3 <= 128 %}
loop:
    {{ product() }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{ cr.penultimate }} loop ;;
    HALT ;;
{% else %}
    SET LR3 {{ cr.group_rows }} ;;
loop:
    {{ product() }} LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ; BNE LR3 CR0 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR3 {{ cr.group_rows }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{ cr.penultimate }} loop ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{ cr.penultimate }} loop ;;
    HALT ;;
{% endif %}
