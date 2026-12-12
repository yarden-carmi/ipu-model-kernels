    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
pixel:
    SET LR7 LR2 ;;
{% for tile in range((in0_d1 + 127) // 128) %}
    SET LR8 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
gather_{{ tile }}:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; LD.MULT R0 LR7 {{ cr.operand }} ; INC LR8 1 ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.channel_rows }} ; BLT.S LR8 {{ cr.last_count if tile == (in0_d1 - 1) // 128 else cr.full_count }} gather_{{ tile }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if tile == (in0_d1 - 1) // 128 else 'CR15' }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endfor %}
    INC LR5 1 ; INC LR6 1 ; INC.MODP2 LR4 CR1 7 ;;
    BNE LR4 CR0 no_advance ;;
    INC LR2 1 ;;
no_advance:
{% if in0_d3 % 128 != 0 %}
    BLT.S LR6 LR13 not_row_end ;;
    SET LR6 CR0 ; SET LR4 CR0 ; INC LR2 1 ;;
not_row_end:
{% endif %}
    BLT.S LR5 {{ cr.spatial }} pixel ;;
    ADD LR2 LR2 LR14 ; INC LR1 1 ; BLT.S LR1 LR15 batch ;;
    HALT ;;
