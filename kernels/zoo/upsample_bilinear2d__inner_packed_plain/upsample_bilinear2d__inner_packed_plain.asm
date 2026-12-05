{% macro tap(weight, first) %}
    MULT.EE LR12 {{ weight }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR9 {{ cr.active }}.H ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
out_y:
    SET LR14 LR6 ; SET LR15 LR7 ;;
    BNE LR5 CR0 y_right ;;
    BEQ LR4 CR0 y_ready ;;
    BNE LR7 CR0 y_left_same_row ;;
    DEC LR14 1 ; SET LR15 {{ cr.in0_d3 }} ; B y_ready ;;
y_left_same_row:
    SET LR15 CR0 ; B y_ready ;;
y_right:
    SET LR13 LR4 ;;
    INC LR13 1 ;;
    BGE.S LR13 {{ cr.in0_d2 }} y_ready ;;
    BEQ LR7 CR0 y_right_same_row ;;
    INC LR14 1 ; SET LR15 CR0 ; B y_ready ;;
y_right_same_row:
    SET LR15 {{ cr.in0_d3 }} ;;
y_ready:
    ADD LR12 LR2 LR6 ; ADD LR14 LR2 LR14 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT R1 LR14 {{ cr.in0 }} ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
out_x:
    SET LR11 LR8 ;;
    BNE LR10 CR0 x_right ;;
    BEQ LR8 CR0 x_ready ;;
    DEC LR11 1 ; B x_ready ;;
x_right:
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.in0_d3 }} x_ready ;;
    DEC LR11 1 ;;
x_ready:
    ADD LR12 LR7 LR8 ;;
    {{ tap(cr.weight9, true) }}
    ADD LR12 LR7 LR11 ;;
    {{ tap(cr.weight3, false) }}
    ADD LR12 LR15 LR8 ;;
    INC LR12 128 ;;
    {{ tap(cr.weight3, false) }}
    ADD LR12 LR15 LR11 ;;
    INC LR12 128 ;;
    {{ tap(cr.weight1, false) }}
    INC LR9 1 ; INC LR10 1 ;;
    BNE LR10 CR1 x_advance ;;
    B x_done ;;
x_advance:
    SET LR10 CR0 ; INC LR8 1 ;;
x_done:
    BLT.S LR9 {{ cr.ow }} out_x ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; INC LR5 1 ;;
    BNE LR5 CR1 y_advance ;;
    B y_done ;;
y_advance:
    SET LR5 CR0 ; INC LR4 1 ;;
    BEQ LR7 CR0 y_set_odd ;;
    SET LR7 CR0 ; INC LR6 1 ; B y_done ;;
y_set_odd:
    SET LR7 {{ cr.in0_d3 }} ;;
y_done:
    BLT.S LR3 {{ cr.oh }} out_y ;;
    ADD LR2 LR2 {{ cr.batch_step }} ;;
    BLT.S LR1 {{ cr.output_rows }} channel ;;
    HALT ;;
