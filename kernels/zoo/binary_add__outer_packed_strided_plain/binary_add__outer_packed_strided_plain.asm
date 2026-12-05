    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
row:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
{% if out0_d1 % (128 // out0_d0) != 0 %}
    ADD LR13 LR12 CR1 ;;
    BLT.S LR13 LR14 full_count ;;
    SET LR13 {{ cr.valid }} ; B preload ;;
full_count:
{% endif %}
    SET LR13 {{ cr.lanes }} ;;
preload:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather:
    MULT.EE LR5 CR1 0 LR10 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    INC LR9 1 ; ADD LR4 LR4 LR14 ; INC LR6 1 ;;
    ADDBI LRD2 1 ; BLT.S LR6 {{ cr.in0_d2 }} advance_done ;;
    SET LR6 CR0 ; SUB LR4 LR4 LR15 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.in0_d1 }} next_b ;;
    SET LR7 CR0 ; SET LR4 CR0 ; INC LR11 1 ;;
    SET LR5 LR11 ; B advance_done ;;
next_b:
    ADD LR5 LR5 {{ cr.in0_d0 }} ;;
    BLT.S LR5 {{ cr.lanes }} advance_done ;;
    DEC LR5 128 ; INC LR4 1 ;;
advance_done:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR9 LR13 gather ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR10 CR1 0 LR10 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if out0_d1 % (128 // out0_d0) != 0 %}
    ADD LR13 LR12 CR1 ;;
    BLT.S LR13 LR14 full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B stored ;;
full_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% if out0_d1 % (128 // out0_d0) != 0 %}
stored:
{% endif %}
    INC LR8 1 ; INC LR12 1 ;;
    BLT.S LR12 LR14 row ;;
    SET LR12 CR0 ; BLT.S LR8 {{ cr.rows }} row ;;
    HALT ;;
