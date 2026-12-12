{% if in0_d0 in [1, 2, 4] and in0_d1 <= 256 %}
{# Each packed output row interleaves batches inside the row dimension. #}
{% macro inc(reg, n) %}
{% for k in range(n // 127) %} INC {{reg}} 127 ;; {% endfor %}
{% if n % 127 %} INC {{reg}} {{n % 127}} ;; {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ;;
{% for chunk in range((in0_d2 + 127) // 128) %}
    SET LR3 CR0 ; SET LR12 CR0 ;;
    {{inc('LR12', [128, in0_d2 - chunk * 128] | min - 1)}}
pixel_new_{{chunk}}:
{% for row in range(2 * in0_d0) %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; SET LR8 CR0 ; SET LR1 LR10 ;;
    DEC LR8 1 ;;
    {{inc('LR1', row * (128 // in0_d0) * ((in0_d2 + 127) // 128))}}
{% set count = [128 // in0_d0, [0, in0_d1 - row * (128 // in0_d0)] | max] | min %}
{% if count %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    {{inc('LR6', count - 1)}}
slot_new_{{chunk}}_{{row}}:
    SET LR7 LR1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% for b in range(in0_d0) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 {% if not loop.last %}; ADD LR7 LR7 {{cr.batch_step}} ; LD.MULT R0 LR7 {{cr.in0}}{% else %}; ADD LR1 LR1 {{cr.step}} ; INC LR5 1 {% if count > 1 %}; BLT.S LR5 LR6 slot_new_{{chunk}}_{{row}}{% endif %}{% endif %} ;;
{% endfor %}
{% endif %}
    INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if count == 0 %}{{cr.out_batch}}{% elif count * in0_d0 < 128 %}{{cr.tail}}{% else %}{{cr.full_ds}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR3 LR12 pixel_new_{{chunk}} ;;
    INC LR10 1 ;;
{% endfor %}
    HALT ;;
{% else %}
{# Keep the first source row in R1 across all pixels of a chunk. #}
{% macro gather(n, tag, ds) %}
{% if n > 1 %}
    SET LR8 CR0 ; ADD LR7 LR1 {{cr.step}} ; MULT.EE LR4 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if n <= 32 %}
{% for i in range(n - 2) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.step}} ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% endfor %}
{% else %}
    SET LR14 CR0 ;;
    INC LR14 {{n - 3}} ;;
gather_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR7 LR7 {{cr.step}} ; LD.MULT R0 LR7 {{cr.in0}} ; BLT.S LR8 LR14 gather_{{tag}} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; ADD LR2 LR2 {{cr.out_step}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% else %}
    MULT.EE LR4 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ; ADD LR2 LR2 {{cr.out_step}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endif %}
{% endmacro %}

{% macro pixels(n, count, tag, ds) %}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR4 CR1 ;;
    ADD LR1 LR10 LR11 ; INC LR4 127 ; LD.MULT R1 LR1 {{cr.in0}} {% if count > 1 %}; INC LR5 {{count - 1}}{% endif %} ;;
pixel_{{tag}}:
    {{gather(n, tag, ds)}}
    INC LR3 1 ; INC LR4 1 {% if count > 1 %}; BLT.S LR3 LR5 pixel_{{tag}}{% endif %} ;;
{% endmacro %}

{% macro block(n, tag, ds) %}
    SET LR11 CR0 ; ADD LR2 LR9 LR6 ;;
    SUB LR2 LR2 {{cr.out_step}} ;;
{% if in0_d2 // 128 %}
chunk_{{tag}}:
    {{pixels(n, 128, tag ~ '_full', ds)}}
    INC LR11 1 {% if in0_d2 // 128 > 1 %}; BLT.S LR11 LR13 chunk_{{tag}}{% endif %} ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{pixels(n, in0_d2 % 128, tag ~ '_tail', ds)}}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ; SET LR13 CR0 ;;
{% set last = [0, in0_d2 // 128 - 1] | max %}
{% for i in range(last // 127) %}
    INC LR13 127 ;;
{% endfor %}
{% if last % 127 %}
    INC LR13 {{last % 127}} ;;
{% endif %}
batch:
    SET LR10 LR12 ; SET LR6 CR0 ;;
{% if in0_d1 // 128 %}
blocks:
    {{block(128, 'full', cr.full_ds)}}
    ADD LR10 LR10 {{cr.block_step}} ; INC LR6 1 {% if in0_d1 // 128 > 1 %}; BLT.S LR6 {{cr.blocks_end}} blocks{% endif %} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{block(in0_d1 % 128, 'tail', cr.tail)}}
{% endif %}
    ADD LR12 LR12 {{cr.batch_step}} ; ADD LR9 LR9 {{cr.out_batch}} ; INC LR15 1 {% if in0_d0 > 1 %}; BLT.S LR15 {{cr.batch_end}} batch{% endif %} ;;
    HALT ;;
{% endif %}
