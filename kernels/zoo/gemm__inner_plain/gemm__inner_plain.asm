{% set full = cr.width ~ '.L' %}
{% set tail = cr.width ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{full}} {{qi}} ; ACC.ADD {{extra}} ;;
{% endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{qr}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR8 ;;
{% endmacro %}
{% macro lanes(label, bound) %}
{{label}}:
    {{mac('; INC LR1 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.w ~ ' LR0 ; INC LR3 1 ; BLT.S LR3 ' ~ bound ~ ' ' ~ label)}}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    SET LR14 {{cr.s0_m}} ; SET LR9 CR0 ;;
    INC LR9 125 ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
row:
    SET LR1 CR0 ; SET LR7 {{cr.tiles}} ;;
tile:
    SET LR2 LR12 ; SET LR4 {{cr.chunks}} ; LD.MULT R0 LR1 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; DEC LR4 1 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{% if s0_k > 128 %}
chunk:
    SET LR3 LR10 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
    {{lanes('lane', 'LR9')}}
    {# The last MAC consumes the old R0 and brings in the next input row. #}
    {{mac('; INC LR3 1 ; INC LR2 1 ; DEC LR4 1 ; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; BNE LR4 CR1 chunk')}}
{% endif %}
    SET LR3 LR10 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
{% set live = (s0_k - 1) % 128 + 1 %}
{% if live == 128 %}
    {{lanes('last_lane', 'LR9')}}
{% elif live > 1 %}
    SET LR5 CR0 ;;
    {% if live == 2 %}DEC LR5 1 ;;{% elif live > 3 %}INC LR5 {{live - 3}} ;;{% endif %}
    {{lanes('last_lane', 'LR5')}}
{% endif %}
    {{mac('; INC LR3 1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR8 ' ~ cr.in1)}}
{% if s0_n % 128 and s0_n > 128 %}
    BEQ LR7 CR1 tail_store ;;
    {{store(full)}}
    B advance ;;
tail_store:
{% endif %}
    {{store(tail if s0_n % 128 else full)}}
advance:
    INC LR8 1 ; DEC LR7 1 ; BNE LR7 CR1 tile ;;
    SET LR12 LR2 ; DEC LR14 1 ; BNE LR14 CR1 row ;;
    HALT ;;
