    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
batch:
    SET LR10 LR12 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    SET LR6 {% if in0_d2 % 8 == 0 %}{{ cr.index_low }}{% else %}CR0{% endif %} ; SET LR7 {% if in0_d2 % 8 == 0 %}{{ cr.index_high }}{% else %}CR0{% endif %} ;;
item:
    SET LR2 LR10 ; SET LR8 CR0 ; SET LR4 {% if in0_d2 % 8 == 0 %}{{ cr.index_low }}{% else %}CR0{% endif %} ;;
    SET LR5 {% if in0_d2 % 8 == 0 %}{{ cr.index_high }}{% else %}CR0{% endif %} ; SET LR13 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
element:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {% if in0_d2 % 8 == 0 %}0{% else %}7{% endif %} ;;
    ADDBI LRD4 {% if in0_d2 % 8 == 0 %}8{% else %}1{% endif %} ; ADDBI LRD6 {% if in0_d2 % 8 == 0 %}8{% else %}1{% endif %} ; INC LR8 {% if in0_d2 % 8 == 0 %}8{% else %}1{% endif %} ;;
    INC LR13 {% if in0_d2 % 8 == 0 %}8{% else %}1{% endif %} ; INC LR9 {% if in0_d2 % 8 == 0 %}8{% else %}1{% endif %} ;;
    BEQ LR9 {{ cr.lanes }} store_full ;;
after_store:
    BEQ LR8 {{ cr.channel_end }} next_item ;;
    BEQ LR13 {{ cr.lanes }} next_input ;;
    BEQ CR0 CR0 element ;;
next_input:
    SET LR4 {% if in0_d2 % 8 == 0 %}{{ cr.index_low }}{% else %}CR0{% endif %} ; SET LR5 {% if in0_d2 % 8 == 0 %}{{ cr.index_high }}{% else %}CR0{% endif %} ; SET LR13 CR0 ;;
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ CR0 CR0 element ;;
store_full:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR9 CR0 ; SET LR6 {% if in0_d2 % 8 == 0 %}{{ cr.index_low }}{% else %}CR0{% endif %} ;;
    SET LR7 {% if in0_d2 % 8 == 0 %}{{ cr.index_high }}{% else %}CR0{% endif %} ; BEQ CR0 CR0 after_store ;;
next_item:
    ADD LR10 LR10 {{ cr.item_step }} ; INC LR3 1 ; BLT.S LR3 {{ cr.item_end }} item ;;
    BEQ LR9 CR0 batch_done ;;
    ACTIVATE.QUANTIZE identity {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
batch_done:
    ADD LR12 LR12 {{ cr.chunks }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batch_end }} batch ;;
    HALT ;;
