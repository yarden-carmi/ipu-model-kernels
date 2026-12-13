{# Gather the neighbour's packed dimension-0 lanes directly from input. #}
{% macro group(n, tag) %}
{% if in0_d0 <= 4 %}
    SET LR8 LR10 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for slot in range(n) %}
    SET LR1 LR8 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% for batch in range(in0_d0) %}
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 {% if not loop.last %}; ADD LR1 LR1 {{cr.batchstep}} ; LD.MULT R0 LR1 {{cr.in0}}{% endif %} ;;
{% endfor %}
    ADD LR8 LR8 {{cr.stride}} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.fulltail if n == 32 else cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR6 CR0 ; SET LR8 LR10 ; SET LR4 CR0 ;;
{{tag}}_slot:
    SET LR1 LR8 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{{tag}}_batch:
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; ADD LR1 LR1 {{cr.batchstep}} ; INC LR5 1 ;;
    INC.MODP2 LR4 CR1 7 ;;
    BNZ LR4 {{tag}}_notfull ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{{tag}}_notfull:
    LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 {{cr.lane}} {{tag}}_batch ;;
    ADD LR8 LR8 {{cr.stride}} ; INC LR6 1 ;;
    {% if n > 1 %}SET LR14 CR0 ;; INC LR14 {{n}} ;; BLT.S LR6 LR14 {{tag}}_slot ;;{% endif %}
    {% if (n * in0_d0) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.fulltail if n == 32 else cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% endif %}
    {% if n < 32 and ((32 * in0_d0 + 127) // 128 - (n * in0_d0 + 127) // 128) > 0 %}
    SET LR14 CR0 ;;
{{tag}}_pad:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR14 1 ; BLT.S LR14 {{lr.chunks}} {{tag}}_pad ;;
    {% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; SET LR12 CR0 ; DEC LR2 1 ;;
channel:
    SET LR10 LR9 ; SET LR7 CR0 ;;
{% if in0_d2 // 32 %}
groups:
    {{group(32, 'full')}}
    ADD LR10 LR10 {{cr.offset}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} groups ;;
{% endif %}
{% if in0_d2 % 32 %}
    {{group(in0_d2 % 32, 'tail')}}
{% endif %}
    INC.MODP2 LR12 CR1 7 ;;
    BNZ LR12 channel_same ;;
    INC LR9 1 ;;
channel_same:
    INC LR3 1 ; BLT.S LR3 {{cr.rows}} channel ;;
    HALT ;;
