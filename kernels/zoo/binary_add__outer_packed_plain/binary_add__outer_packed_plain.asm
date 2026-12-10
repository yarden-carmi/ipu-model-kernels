{% set multiple = out0_d2 % 128 == 0 %}
{% set width = (out0_d2 + 127) // 128 %}
{% set step_lane = (in0_d0 * in0_d1) % 128 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR11 {{ cr.rows }} ;;
    SET LR13 {{ cr.d1m1 }} ; SET LR14 CR0 ;;
row_start:
    SET LR7 {{ cr.width_minus1 }} ;;
{% if multiple %}    INC LR7 1 ;;
{% endif %}
{% if multiple or width > 1 %}
full_chunk:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
elem_full:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR6 1 ;;
    ADD LR2 LR2 {{ cr.step_row }} ; ADDBI LRD4 1 ; BLT.S LR6 {{ cr.c128 }} elem_full ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR15 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR1 1 ;;
    DEC LR7 1 ;;
    BNE LR7 CR0 full_chunk ;;
{% endif %}
{% if not multiple %}
tail_chunk:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
elem_tail:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR6 1 ;;
    ADD LR2 LR2 {{ cr.step_row }} ; ADDBI LRD4 1 ; BLT.S LR6 {{ cr.tail_len }} elem_tail ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR15 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR1 1 ;;
{% endif %}
    DEC LR11 1 ;;
    BEQ LR11 CR0 done ;;
    BEQ LR13 CR0 jb_wrap ;;
    INC LR9 {{ in0_d0 }} ; DEC LR13 1 ; B jb_div ;;
jb_wrap:
    SET LR13 {{ cr.d1m1 }} ; INC LR14 1 ; SET LR9 LR14 ;;
jb_div:
    SET LR12 LR9 ; SET LR2 CR0 ;;
div_loop:
    BLT.S LR12 {{ cr.c128 }} div_done ;;
    SUB LR12 LR12 {{ cr.c128 }} ; INC LR2 1 ; B div_loop ;;
div_done:
    SET LR3 LR12 ; B row_start ;;
done:
    HALT ;;
