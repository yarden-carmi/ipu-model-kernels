    # The required lane-axis change gathers each output column from input rows.
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR14 CR0 ; SET LR13 {{ cr.chunks }} ;;
    DEC LR13 1 ;;
batch_loop:
    SET LR1 CR0 ; SET LR5 LR4 ; SET LR8 CR0 ;;
x_loop:
    SET LR2 CR0 ; SET LR6 LR5 ;;
c_loop:
    SET LR7 LR6 ; SET LR10 CR0 ;;
chunk_loop:
    SET LR9 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR9 1 ;;
{% if in0_d2 > 128 and in0_d2 % 128 %}
    BEQ LR10 LR13 tail_limit ;;
    INC LR12 126 ; B gather ;;
tail_limit:
    {% if in0_d2 % 128 == 1 %}DEC LR12 1{% else %}INC LR12 {{ in0_d2 % 128 - 2 }}{% endif %} ; B gather ;;
    {% else %}
    {% if in0_d2 == 1 %}DEC LR12 1{% else %}INC LR12 {{ [in0_d2, 128] | min - 2 }}{% endif %} ;;
    {% endif %}
gather:
    MULT.EE LR8 CR1 0 LR14 CR12.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 CR12.L ; INC LR9 1 ; ADD LR7 LR7 {{ cr.ic }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR9 LR12 gather ;;
gathered:
    LD.MULT R1 LR3 {{ cr.operand }} ; SET LR14 CR0 ;;
    SET LR12 CR0 ;; INC LR12 128 ;;
    {% if in0_d2 > 128 and in0_d2 % 128 %}
    BEQ LR10 LR13 store_tail ;;
    MULT.VE LR12 CR1 0 LR14 CR12.H {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR12.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
store_tail:
    {% endif %}
    MULT.VE LR12 CR1 0 LR14 CR12.H {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; INC LR10 1 ; BLT.S LR10 LR13 chunk_loop ;;
    ADD LR6 LR6 {{ cr.plane }} ; INC LR2 1 ; BLT.S LR2 {{ cr.cend }} c_loop ;;
    DEC LR12 1 ;;
    INC LR8 1 ; INC LR1 1 ; BLT.S LR8 LR12 x_continue ;;
    SET LR8 CR0 ; INC LR5 1 ;;
x_continue:
    BLE.S LR1 {{ cr.xend }} x_loop ;;
    ADD LR4 LR4 {{ cr.batch }} ; INC LR0 1 ; BLT.S LR0 LR15 batch_loop ;;
    HALT ;;
