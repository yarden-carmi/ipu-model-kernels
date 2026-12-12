{# Gather channels from their height-lane rows into each output row. #}
{% macro channels(tag, limit, ds) %}
    SET LR9 CR0 ;;
channel_{{tag}}:
    LD.MULT R0 LR8 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one_ds}}.L ;;
    ADD LR8 LR8 {{cr.channel_step}} ; INC LR9 1 ;;
    BLT.S LR9 {{limit}} channel_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ; INC LR6 1 ;;
{% endmacro %}
{% macro height_block(tag, limit) %}
    SET LR5 CR0 ; SET LR4 LR2 ;;
height_{{tag}}:
    SET LR12 CR0 ; SET LR3 LR4 ;;
width_{{tag}}:
{% if in0_d1 <= 32 %}
    SET LR8 LR3 ; SET LR9 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR9 1 ;;
{% for c in range(in0_d1) %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one_ds}}.L ; INC LR9 1 {% if not loop.last %}; ADD LR8 LR8 {{cr.channel_step}} ; LD.MULT R0 LR8 {{cr.in0}}{% else %}; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.channel_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ; INC LR6 1{% endif %} ;;
{% endfor %}
{% else %}
    SET LR8 LR3 ;;
{% if in0_d1 // 128 > 0 %}
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ in0_d1 // 128 }} ;;
channel_block_{{tag}}:
    {{ channels(tag ~ '_full', 'LR15', cr.full_ds) }}
    INC LR13 1 ;;
    BLT.S LR13 LR14 channel_block_{{tag}} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ channels(tag ~ '_tail', cr.channel_count, cr.channel_ds) }}
{% endif %}
{% endif %}
    INC LR3 1 ; INC LR12 1 ;;
    BLT.S LR12 {{cr.width_count}} width_{{tag}} ;;
    INC LR5 1 ;;
    BLT.S LR5 {{limit}} height_{{tag}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ; SET LR15 CR0 ; DEC LR6 1 ;;
    INC LR15 128 ;;
batch:
    SET LR2 LR1 ; SET LR11 CR0 ;;
{% if in0_d2 // 128 > 0 %}
block:
    {{ height_block('full', 'LR15') }}
    ADD LR2 LR2 {{cr.width_count}} ; INC LR11 1 ;;
    BLT.S LR11 {{cr.height_full_blocks}} block ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ height_block('tail', cr.height_tail) }}
{% endif %}
    ADD LR1 LR1 {{cr.batch_step}} ; INC LR10 1 ;;
    BLT.S LR10 {{cr.batch_count}} batch ;;
    HALT ;;
