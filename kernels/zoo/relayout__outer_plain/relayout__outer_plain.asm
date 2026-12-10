{# Gather each output row, preserving the input's packed width groups. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
plane:
    SET LR15 CR0 ;;
height_loop:
    SET LR2 LR11 ; SET LR10 LR15 ;;
height_mod:
    BLT.S LR10 {{ cr.full }} height_ready ;;
    DEC LR10 128 ; INC LR2 1 ;; B height_mod ;;
height_ready:
    SET LR4 LR10 ; SET LR3 LR2 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    ADDB LRD6 LR10 ;;
width_loop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; INC LR13 1 ; INC LR14 1 ; INC LR5 1 ;;
    ADDBI LRD8 1 ;;
    {% if in0_d3 > 128 %}
    BLT.S LR5 {{ cr.full }} no_store ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR5 CR0 ;;
no_store:
    {% endif %}
    BLT.S LR13 {{ cr.width_limit }} more_width ;; B width_done ;;
more_width:
    {% set pack = 1 %}
    {% if pack > 1 %}
    SET LR6 CR0 ;; INC LR6 {{ pack }} ;;
    BLT.S LR14 LR6 same_group ;;
    INC LR3 {{ (pack * in0_d2 + 127) // 128 }} ; SET LR2 LR3 ; SET LR10 LR4 ;;
    SET LR14 CR0 ;; B width_loop ;;
same_group:
    {% endif %}
    INC LR2 {{ (in0_d2 + 127) // 128 }} ;;
    B width_loop ;;
width_done:
    {% if in0_d3 % 128 or in0_d3 <= 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail_new }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    INC LR15 1 ;; BLT.S LR15 {{ cr.height }} height_loop ;;
    ADD LR11 LR11 {{ cr.plane_rows_new }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.plane_total }} plane ;;
    HALT ;;
