{# Walk the flattened heads view. B is packed along its stored K dimension;
   A and the output carry the M dimension in their lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.kb }}.H ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 64 ;;
head:
    SET LR4 {{ cr.na }}.L ;;
column:
    SET LR5 {{ cr.na }}.H ; SET LR12 CR0 ;;
chunk:
    SET LR8 {{ cr.na }}.L ; SET LR10 CR0 ;;
    SUB LR8 LR8 LR4 ;;
    ADD LR8 LR8 LR1 ;;
divide_width:
    BLT.S LR8 {{ cr.in1_d2 }} width_ready ;;
    SUB LR8 LR8 {{ cr.in1_d2 }} ; INC LR10 1 ; B divide_width ;;
width_ready:
    SET LR9 CR0 ;;
divide_pack:
    BLT.S LR10 LR15 pack_ready ;;
    DEC LR10 64 ; INC LR9 1 ; B divide_pack ;;
pack_ready:
    SET LR11 LR8 ;;
column_address:
    BEQ LR11 CR0 address_ready ;;
    ADD LR9 LR9 {{ cr.brows }} ; DEC LR11 1 ; B column_address ;;
address_ready:
    ADD LR6 LR0 LR12 ; SET LR7 {{ cr.kb }}.L ;;
    SET LR11 {{ cr.in1_d2 }} ;;
    SUB LR11 LR11 LR13 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR7 1 ;;
    BEQ LR7 CR0 store ;;
advance:
    ADD LR6 LR6 {{ cr.na }}.H ; ADD LR8 LR8 LR13 ; ADD LR9 LR9 {{ cr.nb }} ; BLT.S LR8 LR11 load ;;
wrap:
    BLT.S LR8 {{ cr.in1_d2 }} load ;;
    SUB LR8 LR8 {{ cr.in1_d2 }} ; SUB LR9 LR9 {{ cr.wb }} ; INC LR10 1 ;;
    BLT.S LR10 LR15 wrap ;;
    SET LR10 CR0 ; INC LR9 1 ; B wrap ;;
load:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; BGT.S LR7 CR1 advance ;;
store:
    BEQ LR5 CR1 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; INC LR12 1 ; DEC LR5 1 ; BGT.S LR5 CR1 chunk ;;
    DEC LR4 1 ; BGT.S LR4 CR1 column ;;
    ADD LR0 LR0 {{ cr.ka }} ; ADD LR1 LR1 {{ cr.kn }} ; DEC LR3 1 ; BGT.S LR3 CR1 head ;;
    HALT ;;
