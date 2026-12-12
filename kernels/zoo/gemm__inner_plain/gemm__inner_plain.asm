{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro tile(tag, ds, limit, single=false) %}
    LD.MULT R0 LR5 {{cr.in1}} ; SET LR2 LR8 ; SET LR7 {{cr.chunks}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ;;
{{tag}}_chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; SET LR3 LR12 ;;
{% if not single %}
{{tag}}_dot:
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR3 {{full}} ; {{load_weight()}} ; INC LR3 1 ; BLT.S LR3 {{limit}} {{tag}}_dot ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR3 {{full}} ; INC LR3 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 {{tag}}_finish ;;
    {{load_weight()}} ; B {{tag}}_chunk ;;
{{tag}}_finish:
{% if s0_bias %}
    LD.MULT R0 LR6 {{cr.b}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 {{cr.s0_m}} ; SET LR12 CR0 ;;
    DEC LR12 1 ; DEC LR8 1 ;;
row:
    SET LR4 LR12 ; SET LR6 CR0 ;;
{% if s0_n >= 128 %}
    SET LR11 CR0 ;;
    INC LR11 125 ;;
    SET LR10 {{cr.tiles}} ;;
full_tile:
    {{ tile('full', full, 'LR11') }}
    DEC LR10 1 ;;
    BNE LR10 CR0 full_tile ;;
{% endif %}
{% if s0_n % 128 %}
    {{ tile('tail', cr.tail ~ '.L', cr.last_tail, s0_n % 128 == 1) }}
{% endif %}
    SET LR8 LR2 ; DEC LR9 1 ;;
    BNE LR9 CR0 row ;;
    HALT ;;
