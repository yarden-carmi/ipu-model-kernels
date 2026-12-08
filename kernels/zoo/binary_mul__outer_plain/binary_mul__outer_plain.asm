{# Read and write the same lane-2 layout, avoiding a lane transpose. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SUB LR2 LR0 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d2 > 128 and in0_d2 % 128 != 0 %}
    SET LR3 {{ cr.group_rows }} ; DEC LR3 1 ;;
{% endif %}
loop:
{% if in0_d3 == 2 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
{% elif (in0_d3 < 128 and in0_d3 != 32) or in0_d3 >= 128 %}
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
{% endif %}
{% if in0_d2 > 128 and in0_d2 % 128 != 0 %}
    ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; DEC LR3 1 ; BNE LR3 CR0 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR3 {{ cr.group_rows }} ; DEC LR3 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.limit_rows }} loop ;;
    HALT ;;
full_store:
{% else %}
    ; LD.MULT R0 LR1 {{ cr.in0 }}
{% endif %}
    {% if in0_d2 <= 128 or in0_d2 % 128 == 0 %}; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_ds ~ '.L' if in0_d2 < 128 else cr.ds_pair ~ '.H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; {% if in0_d2 <= 128 or in0_d2 % 128 == 0 %}INC LR1 1 ; {% endif %}INC LR2 1 ; BLT.S {{ 'LR1' if in0_d2 <= 128 or in0_d2 % 128 == 0 else 'LR2' }} {{ cr.penultimate if in0_d2 <= 128 or in0_d2 % 128 == 0 else cr.limit_rows }} loop ;;
    HALT ;;
