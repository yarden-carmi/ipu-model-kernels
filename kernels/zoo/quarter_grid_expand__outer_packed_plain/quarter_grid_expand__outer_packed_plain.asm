{% macro span(dst, remaining, size, axis) %}
    SET {{ dst }} {{ cr.four }} ; BNE {{ remaining }} {{ size }} {{ axis }}_left_done ;;
    INC {{ dst }} 1 ;;
{{ axis }}_left_done:
    BNE {{ remaining }} CR1 {{ axis }}_right_done ;;
    INC {{ dst }} 1 ;;
{{ axis }}_right_done:
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 {{ cr.in0_d0 }} ;;
batch:
    SET LR8 {{ cr.h }} ;;
source_y:
    {{ span('LR12', 'LR8', cr.h, 'y') }}
    SET LR7 {{ cr.w }} ; SET LR9 LR10 ; SET LR5 CR0 ;;
    SET LR4 CR0 ;;
source_x:
    {{ span('LR11', 'LR7', cr.w, 'x') }}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR15 LR5 ;;
    SET LR13 {{ cr.in0_d1 }} ; SET LR14 CR0 ;;
gather:
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD2 1 ; ADD LR15 LR15 {{ cr.row_step }} ; DEC LR13 1 ;;
    BNE LR13 CR0 gather ;;
    SET LR14 LR12 ; SET LR15 LR9 ;;
replica_y:
    SET LR13 LR11 ;;
replica_x:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    INC LR15 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 replica_x ;;
    ADD LR15 LR15 {{ cr.out0_d3 }} ; DEC LR14 1 ;;
    SUB LR15 LR15 LR11 ;;
    BNE LR14 CR0 replica_y ;;
    BNE LR7 {{ cr.w }} not_first_x ;;
    SET LR10 LR15 ;;
not_first_x:
    ADD LR9 LR9 LR11 ; ADDB LRD0 {{ cr.lane_step }} ; DEC LR7 1 ;;
    INC.MODP2 LR4 CR1 3 ;;
    BNE LR7 CR0 x_check ;;
    B end_x ;;
x_check:
    BNE LR4 CR0 source_x ;;
    INC LR5 1 ; ADDB LRD0 {{ cr.lane_limit }} ;;
    B source_x ;;
end_x:
    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR14 {{ cr.h }} ;;
    SUB LR14 LR14 LR8 ;;
    INC LR14 1 ;;
    ADDB LRD0 LR14 ; DEC LR8 1 ;;
    BNE LR8 CR0 source_y ;;
    DEC LR6 1 ;;
    BNE LR6 CR0 batch ;;
    HALT ;;
