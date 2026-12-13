{% if in0_d0 == 1 and in0_d1 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR8 CR0 ;;
single_row:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{cr.single_rows}} single_row ;;
    HALT ;;
{% elif in0_d0 <= 16 and in0_d1 <= 32 and in0_d0 * in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR8 CR0 ;;
pixel:
    SET LR9 LR1 ;;
{% for b in range(in0_d0) %}
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR4 {{cr.stride}} ; SET LR5 {{cr.offset}} ; SET LR6 {{cr.one}} ;;
    SET LR7 {{cr.rows}} ;;
{% if b %}    ADDBI LRD6 {{b}} ;; {% endif %}
{% for c in range((in0_d1 + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 {{8 - ([8, in0_d1 - c * 8] | min)}} {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 {{8 * in0_d0}}{% endif %}{% if loop.last and b + 1 < in0_d0 %} ; ADD LR9 LR9 {{cr.batchstep}}{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% for i in range(in0_d0 * 2 - 1) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
    INC LR1 1 ; INC LR8 1 ; BLT.S LR8 {{cr.single_rows}} pixel ;;
    HALT ;;
{% else %}
{# Gather packed channel pairs, preloading each next input row. #}
{% macro gather(n, label) %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
{% if n > 3 %}
    SET LR14 CR0 ;;
    INC LR14 {{n // 2 - 1}} ;;
{% endif %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% if n > 3 %}
{{label}}:
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.EE LR13 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.stride}} ; ADD LR3 LR3 {{cr.stride}} ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 LR14 {{label}} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 {% if n >= 2 %}; LD.MULT R0 LR3 {{cr.in0}}{% endif %} ;;
{% if n >= 2 %}
    MULT.EE LR13 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.stride}} ; ADD LR3 LR3 {{cr.stride}} ;;
{% endif %}
{% if n % 2 and n > 1 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full if n == 128 else cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR8 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR10 CR0 ;;
row:
    SET LR7 CR0 ; SET LR9 LR10 ;;
batch:
    SET LR1 LR9 ; ADD LR3 LR9 {{cr.offset}} ;;
{% if 0 < in0_d2 // 128 <= 32 %}
{% for chunk in range(in0_d2 // 128) %}
    {{ gather(128, 'pairs_' ~ chunk) }}
{% endfor %}
{% elif in0_d2 // 128 %}
    SET LR6 CR0 ;;
chunk:
    {{ gather(128, 'pairs') }}
    INC LR6 1 ; BLT.S LR6 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, 'tail_pairs') }}
{% endif %}
    ADD LR9 LR9 {{cr.batchstep}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch ;;
    INC.MODP2 LR12 CR1 7 ; INC.MODP2 LR13 CR1 7 ;;
    BNZ LR12 lane0_ok ;;
    INC LR10 1 ;;
lane0_ok:
    INC LR8 1 ; BLT.S LR8 {{cr.rows}} row ;;
    HALT ;;
{% endif %}
