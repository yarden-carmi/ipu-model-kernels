{# Stream one vector of weights per scalar in the flattened merge view. #}
{% set f = cr.store_ds ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}
MULT.RC.VE LR0 {{scalar}} 0 LR0 {{f}} {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{act}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1
{%- endmacro %}
{% macro step(scalar, first=false, control='') %}
{% if m > 1 %}
    {{mac(scalar, first)}} ; {{load_weight()}} ;;
{% endif %}
    {{mac(scalar, first and m == 1)}} ; {{load_weight()}}{{control}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR5 {{cr.tiles}} ;;
    DEC LR13 1 ; SET LR1 CR0 ;;
    SUB LR1 LR1 {{cr.tiles}} ;;
tile:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR9 {{cr.in0_d2}} ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR7 {{cr.group_config}}.H ; SET LR14 {{cr.tokens}} ;;
token:
    SET LR4 LR13 ;;
    {{load_weight()}} ; SET LR6 LR15 ;;
    {{step('CR1', true)}}
scalar:
    LD.MULT R0 LR2 {{cr.in0}} ; DEC LR6 1 ;;
    {{step('LR3', false, ' ; ADD LR2 LR2 ' ~ cr.channel_stride ~ ' ; DEC LR7 1 ; BNE LR7 CR1 scalar')}}
    SET LR7 {{cr.group_config}}.H ; DEC LR9 1 ; BEQ LR9 CR1 head_end ;;
    INC LR10 1 ; ADD LR3 LR3 LR12 ; BNE LR10 {{cr.last_slot}} reset_channel ;;
    SET LR10 CR0 ;;
    ADD LR8 LR8 {{cr.group_config}}.L ; B new_lane ;;
head_end:
    SET LR9 {{cr.in0_d2}} ; SET LR10 CR0 ; SUB LR8 LR8 {{cr.rewind}} ;;
    INC LR11 1 ;;
    BLT.S LR11 LR12 new_lane ;;
    SET LR11 CR0 ; ADD LR8 LR8 {{cr.batch_stride}} ;;
new_lane:
    SET LR3 LR11 ;;
reset_channel:
    SET LR2 LR8 ;;
{% if in0_d1 > 32 %}
    {# Reconstruct the unwrapped lane from head and slot before dividing. #}
    SET LR3 LR11 ; SET LR0 LR10 ;;
    BEQ LR0 CR0 normalize ;;
slot_offset:
    ADD LR3 LR3 LR12 ; DEC LR0 1 ; BNE LR0 CR1 slot_offset ;;
normalize:
    DEC LR3 128 ;;
    BLT.S LR3 CR0 normalized ;;
    INC LR2 1 ; B normalize ;;
normalized:
    INC LR3 128 ;;
{% endif %}
    BNE LR6 CR0 scalar ;;
{% if n % 128 %}
    BEQ LR5 CR1 tail ;;
{% endif %}
    {{store(f)}} ; ADD LR1 LR1 {{cr.tiles}} ; DEC LR14 1 ; BNE LR14 CR1 token ;;
    B tile_done ;;
{% if n % 128 %}
tail:
    {{store(cr.store_ds ~ '.H')}} ; ADD LR1 LR1 {{cr.tiles}} ; DEC LR14 1 ; BNE LR14 CR1 token ;;
{% endif %}
tile_done:
    SET LR13 LR4 ; DEC LR5 1 ; BEQ LR5 CR1 end ;;
    DEC LR13 1 ; SET LR1 CR0 ;;
    SUB LR1 LR1 LR5 ; B tile ;;
end:
    HALT ;;
