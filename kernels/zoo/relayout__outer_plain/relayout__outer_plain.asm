{# Transpose rows to lanes; neighbours require different lane axes. #}
{% macro gather(n, label) %}
    SET LR4 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR4 1 ;;
{% if n > 1 %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{n - 2}} ;;
{{label}}:
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ; ADD LR1 LR1 {{cr.stride}} ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 LR14 {{label}} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.stride}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full if n == 128 else cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR10 LR9 ; SET LR12 CR0 ;;
    SET LR11 LR13 ;;
row:
    SET LR1 LR10 ; SET LR2 LR11 ;;
    DEC LR2 1 ;;
{% if 0 < in0_d2 // 128 <= 32 %}
{% for i in range(in0_d2 // 128) %}
    {{ gather(128, 'pairs_' ~ i) }}
{% endfor %}
{% elif in0_d2 // 128 > 32 %}
    SET LR6 CR0 ;;
chunk:
    {{ gather(128, 'pairs') }}
    INC LR6 1 ; BLT.S LR6 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, 'tail_pairs') }}
{% endif %}
    INC.MODP2 LR12 CR1 7 ;;
    BNZ LR12 lane_ok ;;
    INC LR10 1 ;;
lane_ok:
    ADD LR11 LR11 {{cr.lane}} ; INC LR8 1 ; BLT.S LR8 {{cr.rows}} row ;;
    ADD LR9 LR9 {{cr.batchstep}} ; ADD LR13 LR13 {{cr.offset}} ; INC LR7 1 ;;
    BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
