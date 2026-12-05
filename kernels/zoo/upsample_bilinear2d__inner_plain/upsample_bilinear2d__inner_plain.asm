{% macro tap(index, weight, first) %}
    MULT.EE {{ index }} {{ weight }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR9 {{ cr.active }}.H ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
out_y:
    SET LR10 LR4 ;;
    BNE LR5 CR0 y_right ;;
    BEQ LR4 CR0 y_neighbor_done ;;
    DEC LR10 1 ; B y_neighbor_done ;;
y_right:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.in0_d2 }} y_neighbor_done ;;
    DEC LR10 1 ;;
y_neighbor_done:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
out_x:
    SET LR11 LR7 ;;
    BNE LR8 CR0 x_right ;;
    BEQ LR7 CR0 x_neighbor_done ;;
    DEC LR11 1 ; B x_neighbor_done ;;
x_right:
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.in0_d3 }} x_neighbor_done ;;
    DEC LR11 1 ;;
x_neighbor_done:
    SET LR14 LR7 ; SET LR15 LR11 ;;
    INC LR14 128 ; INC LR15 128 ;;
    SET LR9 CR0 ; ADD LR12 LR2 LR4 ; ADD LR13 LR2 LR10 ;;
channel:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT R1 LR13 {{ cr.in0 }} ;;
    {{ tap('LR7', cr.weight9, true) }}
    {{ tap('LR11', cr.weight3, false) }}
    {{ tap('LR14', cr.weight3, false) }}
    {{ tap('LR15', cr.weight1, false) }}
    ADD LR12 LR12 {{ cr.in0_d2 }} ; ADD LR13 LR13 {{ cr.in0_d2 }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.in0_d1 }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR6 1 ; INC LR8 1 ;;
    BNE LR8 CR1 x_advance ;;
    B x_done ;;
x_advance:
    SET LR8 CR0 ; INC LR7 1 ;;
x_done:
    BLT.S LR6 {{ cr.ow }} out_x ;;
    INC LR3 1 ; INC LR5 1 ;;
    BNE LR5 CR1 y_advance ;;
    B y_done ;;
y_advance:
    SET LR5 CR0 ; INC LR4 1 ;;
y_done:
    BLT.S LR3 {{ cr.oh }} out_y ;;
    SUB LR2 LR12 LR4 ;;
    INC LR2 1 ;;
    BLT.S LR1 {{ cr.output_rows }} batch ;;
    HALT ;;
