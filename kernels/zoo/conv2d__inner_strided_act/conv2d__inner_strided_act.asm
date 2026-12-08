{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro row(ky, chunk) %}
    {% set base = 'LR0' if chunk == 0 else 'LR9' %}
    LD.MULT.CYCLIC LR6 {{cr.in0}} LR0 ; SET LR15 LR6 ; SET LR13 CR0 ; SET LR14 {{base}} ;;
    LD.MULT.CYCLIC LR15 {{cr.in0}} LR9 ; INC LR15 1 ; {% if ky %}INC LR13 {{3*ky}} ; {% endif %}DEC LR14 1 ;;
    MULT.RC.VE LR14 LR13 0 {{'LR12' if chunk == 0 else 'LR0'}} {{full}} {{qi}} ; ACC.ADD ; INC LR13 1 ;;
    MULT.RC.VE LR14 LR13 0 {{'LR12' if chunk == 0 else 'LR0'}} {{full}} {{qi}} ; ACC.ADD ; INC LR13 128 ;;
    MULT.RC.VE LR14 LR13 0 LR0 {{full}} {{qi}} ; ACC.ADD ; DEC LR13 127 ; INC LR14 1 ;;
    MULT.RC.VE LR14 LR13 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR13 128 ;;
    MULT.RC.VE LR14 LR13 0 LR0 {{cr.masklast ~ '.L' if chunk == 1 else full}} {{qi}} ; ACC.ADD ; DEC LR13 127 ; INC LR14 1 ;;
    MULT.RC.VE LR14 LR13 0 LR0 {{cr.masklast ~ '.L' if chunk == 1 else full}} {{qi}} ; ACC.ADD ; INC LR13 128 {% if chunk == 0 %}; INC LR6 2{% endif %} ;;
    {% if chunk == 1 %}
    MULT.RC.VE LR10 LR13 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{cr.one}}.L ; DEC LR13 119 ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{cr.one}}.L ; INC LR13 128 ; INC LR6 2 ;;
    {% endif %}
{% endmacro %}
{% macro output_row(kind) %}
{% for chunk in range(2) %}
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; SET LR6 LR2 ;;
    MULT.EE LR9 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD {% if kind == 'top' %}; INC LR6 2{% endif %} ;;
    {% for ky in range(3) %}{% if not (kind == 'top' and ky == 0) and not (kind == 'bottom' and ky == 2) %}{{row(ky,chunk)}}{% endif %}{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.masktail ~ '.L' if chunk == 1 else full}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ; SET LR12 CR1 ; DEC LR3 1 ;;
    DEC LR5 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 {{in0_d3}} ; INC LR11 {{in0_d3 - 129}} ;;
channel:
    LD.MULT R0 LR5 {{cr.weights}} ; INC LR5 1 ;;
    LD.MULT R1 LR5 {{cr.weights}} ; INC LR5 1 ; SET LR1 CR0 ;;
    SET LR2 CR0 ;;
    DEC LR2 2 ;;
    {{output_row('top')}}
    INC LR2 2 ; INC LR1 1 ;;
    BEQ LR1 {{cr.heightlast}} bottom ;;
yloop:
    {{output_row('middle')}}
    INC LR2 2 ; INC LR1 1 ; BLT.S LR1 {{cr.middlelast}} yloop ;;
bottom:
    {{output_row('bottom')}}
    INC LR4 1 ; BLT.S LR4 {{cr.channellast}} channel ;;
    HALT ;;
