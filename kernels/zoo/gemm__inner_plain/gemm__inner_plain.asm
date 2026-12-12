{% set tiles = (s0_n + 127) // 128 %}
{% set last_k = (s0_k - 1) % 128 + 1 %}
{% set last_n = (s0_n - 1) % 128 + 1 %}
{% set reverse_carry = s0_m % 128 > 64 %}
{% macro mac(prefetch=false, branch='') %}
    MULT.RC.VE LR0 LR7 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR7 1{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endif %}{{branch}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; DEC LR5 1 ;;
sample:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{tiles}} ; DEC LR4 1 ;;
    SET LR12 LR10 ; SET LR13 LR11 ;;
tile:
    SET LR3 LR2 ; SET LR9 {{cr.chunks}} ; SET LR14 CR0 ;;
    DEC LR3 1 ;;
    DEC LR14 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR3 {{cr.in0}} ; INC LR3 1 ; DEC LR9 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ; SET LR8 CR0 ;;
{% if last_k != 128 %}
    BNE LR9 CR0 full_k ;;
    INC LR8 {{last_k - 1}} ; B prepare ;;
full_k:
{% endif %}
    INC LR8 127 ;;
prepare:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% if last_k == 1 %}
    BEQ LR8 CR0 last_lane ;;
{% endif %}
    DEC LR8 2 ;;
lane:
    {{mac(true, ' ; BLT.S LR7 LR8 lane')}}
last_lane:
    {{mac()}}
    BNE LR9 CR0 chunk ;;

    SET LR8 {{cr.slot}} ; DEC LR6 1 ;;
{% if last_n != 128 %}
    BNE LR6 CR0 residual ;;
    SET LR8 CR0 ;;
    INC LR8 {{last_n}} ;;
{% endif %}
    DEC LR8 1 ;;
residual:
    LD.MULT R0 LR12 {{cr.in1}} ; INC LR14 1 ;;
    MULT.EE LR13 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; AGG.SUM LR14 {{cr.one}}.L ; ADD LR12 LR12 {{cr.res_row_step}} ;;
{% if reverse_carry %}
    SUB LR13 LR13 {{cr.res_lane_step}} ; BLT.S LR13 {{cr.res_lane_step}} residual_borrow ;;
    BLT.S LR14 LR8 residual ;;
    B residual_done ;;
residual_borrow:
    ADD LR13 LR13 {{cr.slot}} ; DEC LR12 1 ; BLT.S LR14 LR8 residual ;;
residual_done:
{% else %}
    ADD LR13 LR13 {{cr.res_lane_step}} ;;
    BLT.S LR13 {{cr.slot}} residual_next ;;
    SUB LR13 LR13 {{cr.slot}} ; INC LR12 1 ;;
residual_next:
    BLT.S LR14 LR8 residual ;;
{% endif %}
{% if last_n != 128 %}
    BEQ LR6 CR0 tail_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; BNE LR6 CR0 tile ;;
{% if last_n != 128 %}
    B next_sample ;;
tail_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
next_sample:
{% endif %}
    ADD LR2 LR2 {{cr.chunks}} ; INC LR11 1 ; DEC LR1 1 ;;
    BLT.S LR11 {{cr.slot}} sample_next ;;
    SET LR11 CR0 ; INC LR10 1 ;;
sample_next:
    BNE LR1 CR0 sample ;;
    HALT ;;
