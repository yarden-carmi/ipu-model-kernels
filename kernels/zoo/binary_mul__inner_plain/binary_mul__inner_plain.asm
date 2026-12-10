{% set fullds = cr.ds_full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set odd = (in0_d3 % 2 == 1) %}
{% macro group_combined(tag, ds) %}
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR1 LR10 ;;
    DEC LR1 1 ;;
tloop_{{ tag }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR12 ; INC LR1 1 ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ fullds }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD6 -1 ; ADDBI LRD8 {{ 1 - in0_d2 }} ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ fullds }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD6 1 ; ADDBI LRD8 {{ in0_d2 }} ; INC LR4 1 ; BLT.S LR4 {{ cr.t_bound }} tloop_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro group_single(tag, ds) %}
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR1 LR10 ;;
    DEC LR1 1 ;;
tloop_{{ tag }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR12 ; INC LR1 1 ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ fullds }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ;;
    ADDBI LRD8 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.t_bound }} tloop_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    SET LR11 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;; DEC LR5 1 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ fullds }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ fullds }} {{ qi }} {{ cr.buf }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.buf }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ fullds }} {{ qi }} {{ cr.buf }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.buf }} ;;
plane_loop:
    SET LR11 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if in0_d2 <= 64 %}
    ADDBI LRD6 1 ;;
{% endif %}
{% if in0_d2 <= 64 %}
q_loop:
    {{ group_combined('q', cr.ds_pair ~ '.L') }}
    INC LR11 1 ; ADDBI LRD6 2 ; BLT.S LR11 {{ cr.q_bound }} q_loop ;;
{% if odd %}
    {{ group_combined('tail', cr.ds_pair ~ '.H') }}
{% endif %}
{% else %}
q_loop:
    {{ group_single('q0', cr.ds_pair ~ '.L') }}
    ADDBI LRD6 1 ;;
    {{ group_single('q1', cr.ds_pair ~ '.L') }}
    INC LR11 1 ; ADDBI LRD6 1 ; BLT.S LR11 {{ cr.q_bound }} q_loop ;;
{% if odd %}
    {{ group_single('tail', cr.ds_pair ~ '.L') }}
{% endif %}
{% endif %}
    ADD LR10 LR10 {{ cr.plane_rows }} ; INC LR3 1 ; BLT.S LR3 {{ cr.planes_m1 }} plane_loop ;;
    HALT ;;
