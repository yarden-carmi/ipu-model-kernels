{% set fullds = cr.ds_full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set odd = (in0_d3 % 2 == 1) %}
{% macro group(tag, ds, mask, desthi) %}
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 {{ desthi }} ;;
    SET LR1 LR10 ;;
    DEC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR12 ; INC LR1 1 ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ fullds }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 {{ mask }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR5 ; INC LR4 1 ;;
{% if in0_d2 <= 2 %}    BGE.S LR4 {{ cr.t_bound }} tdone_{{ tag }} ;;
{% endif %}pair_{{ tag }}:
    MULT.RC.VV LR5 R0 0 LR12 {{ fullds }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 {{ mask }} ; ADDBI LRD8 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR12 ; INC LR4 1 ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ fullds }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 {{ mask }} ; ADDBI LRD8 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR5 ; INC LR4 1 ; BLT.S LR4 LR15 pair_{{ tag }} ;;
{% if in0_d2 % 2 == 0 %}    MULT.RC.VV LR5 R0 0 LR12 {{ fullds }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 {{ mask }} ; ADDBI LRD8 1 ; INC LR4 1 ;;
{% endif %}tdone_{{ tag }}:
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
    SET LR5 CR0 ;; INC LR5 128 ;;
    SET LR15 {{ cr.t_bound }} ;; DEC LR15 1 ;;
    SET LR14 CR0 ;; INC LR14 1 ;;
{% for i in range(24) %}    ADD LR14 LR14 LR14 ;;
{% endfor %}    SET LR13 {{ cr.t_bound }} ;;
{% for i in range(24) %}    ADD LR13 LR13 LR13 ;;
{% endfor %}    ADD LR13 LR13 LR14 ;;
plane_loop:
    SET LR11 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if in0_d2 <= 64 %}
    SET LR7 LR14 ;;
{% endif %}
{% if in0_d2 <= 64 %}
q_loop:
    {{ group('q', cr.ds_pair ~ '.L', 6, 'LR13') }}
    INC LR11 1 ; ADDBI LRD6 2 ; BLT.S LR11 {{ cr.q_bound }} q_loop ;;
{% if odd %}
    {{ group('tail', cr.ds_pair ~ '.H', 6, 'LR13') }}
{% endif %}
{% else %}
q_loop:
    {{ group('q0', cr.ds_pair ~ '.L', 7, 'CR0') }}
    ADDBI LRD6 1 ;;
    {{ group('q1', cr.ds_pair ~ '.L', 7, 'CR0') }}
    INC LR11 1 ; ADDBI LRD6 1 ; BLT.S LR11 {{ cr.q_bound }} q_loop ;;
{% if odd %}
    {{ group('tail', cr.ds_pair ~ '.L', 7, 'CR0') }}
{% endif %}
{% endif %}
    ADD LR10 LR10 {{ cr.plane_rows }} ; INC LR3 1 ; BLT.S LR3 {{ cr.planes_m1 }} plane_loop ;;
    HALT ;;
