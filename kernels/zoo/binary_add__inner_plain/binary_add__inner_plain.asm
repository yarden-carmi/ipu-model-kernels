{# Sum in the input layout, then gather each output column. #}
    SET LR1 CR0 ;;
sum_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    SET LR3 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.temp }} LR3 ; INC LR1 1 ; BLT.S LR1 LR2 sum_loop ;;
    SET LR7 CR0 ; SET LR6 CR0 ;;
plane:
    SET LR4 LR12 ; SET LR5 CR0 ; SET LR9 CR0 ;;
column:
    SET LR6 CR0 ; SET LR14 LR4 ;;
block:
    SET LR3 CR0 ; SET LR11 LR8 ; SET LR1 LR14 ;;
    SET LR15 {{ cr.block_len }} ;;
{% if out0_d1 > 64 %}
    BLT.S LR6 LR10 gather_setup ;;
    SET LR15 CR0 ;;
    INC LR15 {{ (out0_d1 - 1) % 64 + 1 }} ;;
{% endif %}
gather_setup:
    DEC LR15 1 ;;
    LD.MULT R0 LR1 {{ cr.temp }} ;;
gather:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; LD.MULT R0 LR1 {{ cr.temp }} ; ADD LR11 LR11 LR13 ; ADD LR1 LR1 {{ cr.src_stride }} ; INC LR3 1 ; BLT.S LR3 LR15 gather ;;
    SET LR14 LR1 ;;
    SET LR3 LR7 ;;
{% if out0_d1 > 64 %}
    BGE.S LR6 LR10 last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR7 1 ;;
    BEQ LR0 LR0 stored ;;
last_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR7 1 ;;
stored:
    INC LR6 1 ; BLT.S LR6 LR10 block ;;
{% if out0_d1 > 64 %}
    BEQ LR6 LR10 block ;;
{% endif %}
    INC LR5 1 ; ADD LR9 LR9 LR13 ;;
    BLT.S LR5 {{ cr.out0_d2 }} next_column ;;
    ADD LR12 LR12 {{ cr.plane_rows }} ;;
    BLT.S LR12 LR2 plane ;;
    HALT ;;
next_column:
    BGE.S LR9 CR0 column ;;
    SET LR9 CR0 ; INC LR4 1 ; BEQ LR0 LR0 column ;;
