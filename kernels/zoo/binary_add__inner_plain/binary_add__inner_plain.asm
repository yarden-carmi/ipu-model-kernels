{# Gather the two columns of each packed output group in lane order. #}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    DEC LR3 1 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
    INC LR13 127 ; INC LR14 2 ;;
batch:
    SET LR7 CR0 ; SET LR9 LR11 ; SET LR2 CR0 ;;
pair:
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
column:
    SET LR1 LR9 ; SET LR5 CR0 ;;
element:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_one }}.H ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.full_one }}.H ; INC LR5 1 ; INC LR10 1 ; ADD LR1 LR1 {{ cr.column_pairs }} ; BNE LR10 LR13 no_full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR10 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
no_full_store:
    BLT.S LR5 {{ cr.in0_d1 }} element ;;
    INC LR7 1 ; INC LR6 1 ; INC.MODP2 LR2 CR1 7 ;;
    BNE LR2 CR0 no_block_advance ;;
    INC LR9 1 ;;
no_block_advance:
    BEQ LR7 {{ cr.in0_d2 }} end_pair ;;
    BLT.S LR6 LR14 column ;;
end_pair:
    BEQ LR10 CR0 no_tail_store ;;
{% if out0_d2 % 2 %}
    BEQ LR7 {{ cr.in0_d2 }} single_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B no_tail_store ;;
{% if out0_d2 % 2 %}
single_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endif %}
no_tail_store:
    BLT.S LR7 {{ cr.in0_d2 }} pair ;;
    INC LR8 1 ; ADD LR11 LR11 {{ cr.batch_stride }} ;;
    BLT.S LR8 {{ cr.batch_rows }} batch ;;
    HALT ;;
