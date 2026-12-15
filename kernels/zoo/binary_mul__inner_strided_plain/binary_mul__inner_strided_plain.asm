{# A heads view transposed into the packed output. Each input row is read in
   place; each selected lane is multiplied while it is scattered. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; INC LR13 127 ;;
    INC LR15 128 ;;
batch:
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR2 CR0 ;;
group:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
    ADD LR9 LR3 LR5 ;;
element:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR4 {{ cr.nx_scale }} 0 LR14 {{ cr.ds_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds_one }}.L ; ADD LR9 LR9 {{ cr.chunks }} ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR7 {{ cr.out0_d2 }} slot_done ;;
    BNE LR8 LR13 element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; SET LR8 CR0 ;;
    INC LR11 1 ; DEC LR8 1 ; B element ;;
slot_done:
    INC LR4 1 ; INC LR6 1 ; SET LR7 CR0 ;;
    BNE LR4 LR15 no_wrap ;;
    SET LR4 CR0 ; INC LR5 1 ;;
no_wrap:
    SET LR10 CR0 ;;
    {% if out0_d3 % 2 %}
    BNE LR2 {{ cr.groups_last }} pair_slot ;;
    BEQ LR6 CR1 done_odd ;;
pair_slot:
    {% endif %}
    INC LR10 2 ;;
    BEQ LR6 LR10 done_pair ;;
    SET LR10 CR0 ; ADD LR9 LR3 LR5 ;;
    BNE LR8 LR13 element_reset ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; SET LR8 CR0 ;;
    INC LR11 1 ; DEC LR8 1 ;;
element_reset:
    SET LR10 CR0 ; B element ;;
done_pair:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; B group_done ;;
    {% if out0_d3 % 2 %}
done_odd:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ;;
    {% endif %}
group_done:
    INC LR2 1 ; SET LR10 CR0 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.out0_d1 }} head ;;
    ADD LR3 LR3 {{ cr.batch_rows }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} batch ;;
    HALT ;;
