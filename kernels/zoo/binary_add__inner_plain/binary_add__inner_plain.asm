    SET LR0 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
plane_loop:
    SET LR5 CR0 ; SET LR11 LR10 ; SET LR12 CR0 ;;
column_loop:
    SET LR8 LR11 ; SET LR3 CR9 ;;
group_loop:
    SET LR1 LR8 ; SET LR2 CR0 ; SET LR6 LR12 ;;
    DEC LR2 1 ;;
    INC LR6 128 ;;
element_loop:
    {% for i in range(4 if out0_d1 % 4 == 0 else (2 if out0_d1 % 2 == 0 else 1)) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.blocks }} ; DEC LR3 1 ;;
    {% endfor %}
    BEQ LR3 CR0 last_group ;;
    {% if out0_d1 > 128 %}
    BLT.S LR2 LR15 element_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ; ADD LR8 LR8 {{ cr.stride }} ; B group_loop ;;
    {% else %}
    B element_loop ;;
    {% endif %}
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ; INC LR5 1 ; INC LR12 1 ;;
    BLT.S LR12 LR7 next_column ;;
    SET LR12 CR0 ; INC LR11 1 ;;
next_column:
    BLT.S LR5 {{ cr.out0_d2 }} column_loop ;;
    ADD LR10 LR10 LR9 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.out0_d0 }} plane_loop ;;
    HALT ;;
