{# Each output chunk is up to 128 consecutive pixels in the packed group.
   Bias stays in cyclic slots 1 and 2; slot 0 streams activations.
   The branch sees the counter before DEC, while AGG sees the lane after INC. #}
{% macro chunk(name, pixels, ds) %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 CR0 ; SET LR8 CR0 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR3 1 ; INC LR8 {{ pixels - 1 }} ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
{% if pixels > 1 %}
{{ name }}_pixel:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR3 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ; DEC LR8 1 ; BNE LR8 CR1 {{ name }}_pixel ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR3 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ;;
{% else %}
    INC LR8 1 ;;
{{ name }}_pixel:
    SET LR5 {{ cr.blocks }} ; SET LR7 LR15 ; INC LR3 1 ;;
    INC LR7 2 ;;
{{ name }}_block:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; DEC LR5 1 ; BNE LR5 CR1 {{ name }}_block ;;
    DEC LR8 1 ; BNE LR8 CR1 {{ name }}_pixel ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    SET LR1 {{ cr.batches }} ; SET LR9 CR0 ; SET LR13 CR0 ;;
    DEC LR10 1 ; INC LR9 128 ; INC LR13 128 ;;
    INC LR13 128 ;;
batch:
    SET LR6 {{ cr.channels }} ; SET LR15 CR0 ;;
channel:
    SET LR7 LR15 ; SET LR4 LR14 ; SET LR11 {{ cr.groups }} ;;
    DEC LR4 1 ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR9 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR13 ; INC LR7 1 ;;
{% if k <= 128 %}
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ;;
{% endif %}
group:
{% if out0_d2 % 4 != 0 %}
    BEQ LR11 CR1 tail ;;
{% endif %}
{% macro group_body(name, pixels, ds) %}
{% if pixels >= 128 %}
    SET LR12 {{ ds }}.H ;;
{{ name }}_chunk:
    {{ chunk(name ~ '_full', 128, cr.full) }}
    DEC LR12 1 ; BNE LR12 CR1 {{ name }}_chunk ;;
{% endif %}
{% if pixels % 128 %}
    {{ chunk(name ~ '_partial', pixels % 128, ds) }}
{% endif %}
{% endmacro %}
    {{ group_body('group', 4 * out0_d3, cr.tile_ds) }}
    DEC LR11 1 ; BNE LR11 CR1 group ;;
{% if out0_d2 % 4 != 0 %}
    B next_channel ;;
tail:
    {{ group_body('tail', (out0_d2 % 4) * out0_d3, cr.last_ds) }}
{% if (4 * out0_d3 + 127) // 128 > (((out0_d2 % 4) * out0_d3 + 127) // 128) %}
    SET LR12 LR2 ;;
tail_padding:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR12 1 ; BNE LR12 CR1 tail_padding ;;
{% endif %}
next_channel:
{% endif %}
    ADD LR15 LR15 {{ cr.weight_step }} ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR14 LR14 {{ cr.batch }} ; DEC LR1 1 ; BNE LR1 CR1 batch ;;
    HALT ;;
