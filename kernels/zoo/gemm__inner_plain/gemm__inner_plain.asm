{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set chunks = (s0_k + 127) // 128 %}
{% set slots = ['LR1', 'LR3', 'LR12'] %}
{% set resident = [chunks, 3] | min %}
{% macro store(ds) %}
    LD.MULT R0 LR5 {{cr.bias}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; ACC.ADD ; LD.MULT R0 LR5 {{cr.addend}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{oq}} {{cr.out0}} LR5 ;;
    INC LR5 1 ; SET LR6 LR10 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; DEC LR10 1 ;;
    SET LR6 LR10 ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR12 CR0 ;;
    INC LR1 128 ; INC LR3 128 ; INC LR12 128 ;;
    INC LR3 128 ; INC LR12 128 ;;
    INC LR12 128 ;;
channel:
    SET LR7 {{cr.m}} ; SET LR2 CR0 ; SET LR4 LR8 ;;
    DEC LR2 1 ; DEC LR4 1 ;;
    {# Keep the first weight chunks resident across all tokens of this channel. #}
{% for i in range(resident) %}
    LD.MULT.CYCLIC LR4 {{cr.w}} {{slots[i]}} ; INC LR4 1 ;;
{% endfor %}
    SET LR13 LR4 ;;
token:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; INC LR6 1 ; SET LR4 LR13 ;;
{% for i in range(chunks) %}
    {% if i >= resident %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    {% endif %}
    MULT.RC.VV {{slots[i] if i < resident else 'LR0'}} R0 0 LR0 {{full}} {{iq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR6 {{cr.ktail ~ '.L' if loop.last else full}}{% if not loop.last %} ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1{% else %} ; DEC LR7 1 ; BLT.S LR6 {{cr.last_lane}} advance{% endif %} ;;
{% endfor %}
    {{store(full)}}
advance:
    BNE LR7 CR0 token ;;
    DEC LR11 1 ; ADD LR8 LR4 CR1 ; BNE LR9 CR0 pair_end ;;
    SET LR9 CR1 ; B channel ;;
pair_end:
{% if (2 * s0_m) % 128 %}
    {{store(cr.mtail ~ '.L')}}
{% endif %}
    SET LR9 CR0 ; BNE LR11 CR0 channel ;;
    HALT ;;
