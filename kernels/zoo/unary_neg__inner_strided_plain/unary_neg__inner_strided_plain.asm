{% set full = cr.ds_all ~ '.L' %}
{% set store_ds = cr.ds_all ~ '.H' %}
{% set one = cr.ds_one ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro half_loop(suf, sign) %}
loop_{{ suf }}:
    MULT.EE LR6 {{ sign }} 0 LR9 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ one }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.half_m1 }} loop_{{ suf }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    SET LR12 CR0 ; SET LR13 {{ cr.pos_off }} ;;
    BGE.S LR13 LR10 init_sub ;;
    B j_loop ;;
init_sub:
    SUB LR13 LR13 LR10 ; INC LR12 1 ;;
    BGE.S LR13 LR10 init_sub ;;
j_loop:
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR1 CR0 ;;
h_init:
    INC LR3 1 ; SET LR7 CR0 ; SET LR11 LR4 ;;
    ADD LR6 LR5 {{ cr.half_w }} ;;
    BGE.S LR6 LR10 neg_carry ;;
    B neg_load ;;
neg_carry:
    SUB LR6 LR6 LR10 ; INC LR11 1 ;;
neg_load:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    SET LR8 CR0 ;;
    {{ half_loop('n', cr.neg_one) }}
    SET LR6 LR5 ; SET LR7 {{ cr.half_w }} ; SET LR8 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ half_loop('p', 'CR1') }}
    ACTIVATE.QUANTIZE identity {{ store_ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    ADD LR5 LR5 {{ cr.chunk }} ;;
    BGE.S LR5 LR10 carry ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.heads_m1 }} h_init ;;
    B j_next ;;
carry:
    SUB LR5 LR5 LR10 ; INC LR4 1 ;;
    BGE.S LR5 LR10 carry ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.heads_m1 }} h_init ;;
j_next:
    ADD LR13 LR13 {{ cr.chunks }} ;;
    BGE.S LR13 LR10 jn_carry ;;
    INC LR0 1 ; BLT.S LR0 {{ cr.rows_m1 }} j_loop ;;
    B done ;;
jn_carry:
    SUB LR13 LR13 LR10 ; INC LR12 1 ;;
    BGE.S LR13 LR10 jn_carry ;;
    INC LR0 1 ; BLT.S LR0 {{ cr.rows_m1 }} j_loop ;;
done:
    HALT ;;
