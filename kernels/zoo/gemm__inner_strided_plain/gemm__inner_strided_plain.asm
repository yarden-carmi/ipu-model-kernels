{% set f = cr.ds ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set unroll = 8 if in0_d3 % 8 == 0 else 1 %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 {{ extra }} ;;
{% endmacro %}
{% macro residual(next_label) %}
    MULT.EE LR10 CR1 0 LR0 {{ f }} {{ qr }} ; ACC.RESHAPE LRD0 LRD12 7 ; ADD LR9 LR9 {{ cr.res_step }}.L ; BLT.S LR10 {{ cr.lane_limit }}.H {{ next_label }} ;;
    INC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    DEC LR1 1 ; DEC LR6 1 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
row:
    SET LR9 LR7 ; SET LR10 LR8 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR13 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{ cr.lanes }}.L ; SET LR2 LR1 ;;
    DEC LR11 1 ; DEC LR15 2 ; BNE LR11 CR1 gather_pre ;;
    SET LR15 {{ cr.lanes }}.H ;;
    DEC LR15 2 ;;
gather_pre:
    LD.MULT R0 LR9 {{ cr.in1 }} ; BLT.S LR15 CR0 gather_last ;;
gather:
    {{ residual('no_wrap') }}
no_wrap:
    INC.MODP2 LR10 {{ cr.res_step }}.H 7 ; ADDBI LRD12 1 ; INC LR14 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ; BLT.S LR14 LR15 gather ;;
gather_last:
    {{ residual('gather_done') }}
gather_done:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR5 {{ cr.segments }} ; INC.MODP2 LR10 {{ cr.res_step }}.H 7 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
segment:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 CR0 ; INC LR4 1 ;;
    DEC LR3 1 ;;
weights:
{% for i in range(unroll - 1) %}
    {{ mac() }}
{% endfor %}
    BLT.S LR3 {{ cr.lane_limit }}.L weight_next ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; DEC LR5 1 ; INC LR3 1 ; BEQ LR5 CR1 finish ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; BNE LR5 CR0 segment ;;
weight_next:
    {{ mac(' ; BNE LR5 CR0 weights') }}
finish:
    BEQ LR11 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; BNE LR11 CR0 tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR1 LR2 ; INC LR8 1 ;;
    BEQ LR6 {{ cr.out_last }} done ;;
    BLT.S LR8 {{ cr.lanes }}.L row ;;
    SET LR8 CR0 ; INC LR7 1 ; BEQ LR0 CR0 row ;;
done:
    HALT ;;
