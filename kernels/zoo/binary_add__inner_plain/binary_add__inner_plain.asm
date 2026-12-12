{# Gather both input scalars directly into the packed output row. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR15 128 ; INC LR13 127 ; INC LR11 1 ;;
batch:
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
pair:
    SET LR4 CR0 ;;
slot:
    ADD LR1 LR7 LR9 ; SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather:
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR3 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.stride }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR4 1 ; SET LR14 LR5 ; BLT.S LR4 LR13 no_store ;;
    INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; SET LR4 CR0 ;;
no_store:
    BLT.S LR3 {{ cr.height }} gather ;;
    INC LR6 1 ; INC LR8 1 ;;
    BLT.S LR8 LR15 lane_ok ;;
    SET LR8 CR0 ; INC LR9 1 ;;
lane_ok:
    BLT.S LR6 {{ cr.width }} more_slot ;;
    B finish_pair ;;
more_slot:
    INC LR10 1 ; BLT.S LR10 LR11 slot ;;
finish_pair:
    SET LR10 CR0 ;;
    BEQ LR4 CR0 pair_stored ;;
    SET LR14 LR5 ; INC LR5 1 ;;
{% if out0_d2 % 2 %}
    BLT.S LR6 {{ cr.width }} normal_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; B pair_stored ;;
normal_tail:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
pair_stored:
    BLT.S LR6 {{ cr.width }} pair ;;
    ADD LR7 LR7 {{ cr.batch_rows }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.batches }} batch ;;
    HALT ;;
