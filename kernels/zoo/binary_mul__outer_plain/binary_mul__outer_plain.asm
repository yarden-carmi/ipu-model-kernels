{# Process the input directly in the packed output layout. #}
{% macro row() %}
{% if in0_d3 == 2 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.in0 }}
{% else %}
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.in0 }}
{% endif %}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{ cr.penultimate }} loop ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SUB LR2 LR0 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
    {{ row() }}
    HALT ;;
