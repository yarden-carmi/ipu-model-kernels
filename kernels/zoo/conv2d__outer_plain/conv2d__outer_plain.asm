{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set scalar = cr.scalar ~ '.L' %}
{% macro offset(reg,n) %}
{% for i in range(0,n|abs,255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255,(n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(ky,kx) %}
    {% set tag = ky ~ '_' ~ kx %}
    SET LR9 LR5 ;;
    {{ offset('LR9',kx) }}
    BLT.S LR9 CR0 skip_{{tag}} ;;
    BGE.S LR9 {{ cr.in0_d3 }} skip_{{tag}} ;;
    SET LR9 LR7 ;;
    {{ offset('LR9',(ky*in0_d3+kx)*chunks) }}
    {% for c in range(chunks) %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR10 {{ cr.weights }} ; INC LR9 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; AGG.SUM LR14 {{ full }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; AGG.SUM LR14 {{ full }} ; INC LR10 1 ;;
    {% endfor %}
    B end_{{tag}} ;;
skip_{{tag}}:
    INC LR10 {{2*chunks}} ;;
end_{{tag}}:
    NOP ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR0 ;;
    INC LR0 1 ;;
{% endmacro %}
channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    {{ offset('LR4',-padding) }}
    {{ offset('LR6',-padding*(in0_d3+1)*chunks) }}
y:
    SET LR5 CR0 ; SET LR7 LR6 ;;
    {{ offset('LR5',-padding) }}
x:
    LD.MULT R0 LR1 {{cr.weights}} ; SET LR10 LR1 ;;
    MULT.VE LR14 CR1 0 LR14 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR10 1 ;;
{% for ky in range(kh) %}
    SET LR8 LR4 ;;
    {{ offset('LR8',ky) }}
    BLT.S LR8 CR0 skip_y{{ky}} ;;
    BGE.S LR8 {{cr.in0_d2}} skip_y{{ky}} ;;
    {% for kx in range(kw) %}{{tap(ky,kx)}}{% endfor %}
    B end_y{{ky}} ;;
skip_y{{ky}}:
    INC LR10 {{2*chunks*kw}} ;;
end_y{{ky}}:
    NOP ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{scalar}} {{qo}} {{cr.sums}} LR2 ;;
    INC LR2 1 ; INC LR5 {{stride}} ; INC LR7 {{stride*chunks}} ;;
    BLT.S LR5 LR11 x ;;
    {% for s in range(stride) %}ADD LR6 LR6 LR13 ;;{% endfor %}
    INC LR4 {{stride}} ;;
    BLT.S LR4 LR12 y ;;

    SET LR2 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if plane >= 128 %}
    INC LR5 {{plane//128}} ; INC LR6 128 ;;
pack_full:
    SET LR3 CR0 ;;
full_lane:
    LD.MULT.CYCLIC LR2 {{cr.sums}} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR14 {{scalar}} {{qo}} ; AGG.SUM.FIRST LR3 {{scalar}} ; INC LR2 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR6 full_lane ;;
    {{store(full)}}
    DEC LR5 1 ;;
    BNE LR5 CR0 pack_full ;;
    {% endif %}
    {% if plane % 128 %}
    SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{plane % 128}} ;;
tail_lane:
    LD.MULT.CYCLIC LR2 {{cr.sums}} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR14 {{scalar}} {{qo}} ; AGG.SUM.FIRST LR3 {{scalar}} ; INC LR2 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR6 tail_lane ;;
    {{store(cr.tail ~ '.L')}}
    {% endif %}
    {% if plane_rows > (plane+127)//128 %}
    {{store(cr.empty ~ '.L')}}
    {% endif %}
    ADD LR1 LR1 {{cr.filter_rows}} ;;
    BLT.S LR1 {{cr.weight_rows}} channel ;;
    HALT ;;
