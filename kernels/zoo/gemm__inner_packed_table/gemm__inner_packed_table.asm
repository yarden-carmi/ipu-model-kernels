    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR5 CR0 ;; INC LR5 128 ;;
{% set average = act_out0 in ['hardsigmoid', 'hardswish', 'silu'] %}
{% set direct = k <= 64 and n % 128 == 0 %}
{% set fused_silu = direct and act_out0 == 'silu' %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 11 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    DEC LR1 {{ 7 if act_out0 == 'silu' else 9 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
{% endif %}
batch:
{% if in0_d2 * in0_d3 >= 32768 %}
    SET LR12 CR0 ;;
{% for bit in range(22, -1, -1) %}
    ADD LR12 LR12 LR12 ;;
{% if (in0_d2 * in0_d3 // (2 ** bit)) % 2 %}
    INC LR12 1 ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR12 {{ cr.channel_config }}.L ;;
{% endif %}
    SET LR2 LR13 ; SET LR8 CR0 ;;
pixel:
    # LR8 selects a pixel in the original packed input row. Each tile
    # accumulates 128 output channels for that pixel.
    SET LR11 CR0 ; SET LR14 CR0 ;;
tile:
    LD.MULT R1 LR11 {{ cr.b }} ; SET LR1 LR11 ;;
    MULT.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.b }} ;;
    MULT.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.b }} ;;
    MULT.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if direct %}
    # LR14 streams compact coefficient rows across tiles and resets per pixel.
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; SET LR4 LR2 ; SET LR7 LR9 ;;
{% if k > 1 %}
direct_tap:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR14 1 ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; BLT.S CR1 LR7 direct_tap ;;
{% endif %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR14 1 {% if fused_silu %}; LD.MULT R0 LR0 {{ cr.neg }} ; SET LR1 CR0 ; SET LR6 CR0{% endif %} ;;
{% else %}
    SET LR4 LR2 ; SET LR6 LR14 ; SET LR7 LR9 ;;
    BNE {{ cr.qf_in0 }}.L {{ cr.full }}.H split_dot ;;
    # Stream one input and one coefficient row per tap. E1 also uses
    # this path on shapes where the other formats need residual rows.
    ADD LR6 LR6 {{ cr.weight_span }} ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BEQ LR7 CR0 fast_last ;;
fast_tap:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 2 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S CR0 LR7 fast_tap ;;
fast_last:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 2 ;;
    SUB LR14 LR6 {{ cr.weight_span }} ; B activate ;;
split_dot:
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; DEC LR7 1 ;;
{% macro dot(load_next) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {% if load_next %}; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 {% if load_next %}; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR7 1{% endif %} ;;
{% endmacro %}
    BEQ LR7 CR0 last_tap ;;
tap:
    {{ dot(true) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S CR0 LR7 tap ;;
last_tap:
    {{ dot(false) }}
    SET LR14 LR6 ;;
activate:
{% endif %}
{% if act_out0 == 'silu' %}
{% if fused_silu %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR1 9 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
{% else %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endif %}
{% endif %}
{% if act_out0 == 'hardsigmoid' %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 15 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.channel_config }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.channel_config }}.H ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% elif act_out0 == 'hardswish' %}
    SET LR1 CR0 ;; INC LR1 14 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    BEQ {{ cr.qf_in0 }}.L {{ cr.full }}.H generic_store ;;
{% endif %}
{% if average %}
    # Average evenly spaced sub-bin samples to retain small activation values.
{% if not fused_silu %}
    SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 9 ;;
    LD.MULT R0 LR1 {{ cr.neg }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
    INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
{% if act_out0 == 'silu' %}
    INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
    INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
{% endif %}
    DEC LR1 {{ 6 if act_out0 == 'silu' else 8 }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(4 if act_out0 == 'silu' else 2) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 {% endif %} ;;
{% endfor %}
{% set activation = 'identity' %}
{% else %}
{% set activation = 'generic' %}
{% endif %}
{% macro store_tiles(fn, suffix) %}
    BEQ LR14 {{ cr.weight_span }} last_tile_{{ suffix }} ;;
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR11 3 ; B tile ;;
last_tile_{{ suffix }}:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.spatial_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if act_out0 == 'hardswish' and suffix == 'main' %}; B advance_pixel{% endif %} ;;
{% endmacro %}
    {{ store_tiles(activation, 'main') }}
{% if act_out0 == 'hardswish' %}
generic_store:
    {{ store_tiles('generic', 'fast') }}
advance_pixel:
{% endif %}
    INC LR3 1 ; INC LR8 1 ; DEC LR12 1 ;; BEQ LR12 CR0 next_batch ;;
    BNE LR8 {{ cr.spatial_tail }}.L pixel ;;
    SET LR8 CR0 ; INC LR2 1 ; B pixel ;;
next_batch:
    DEC LR15 1 ;; BEQ LR15 CR0 done ;;
    ADD LR13 LR13 LR10 ; B batch ;;
done:
    HALT ;;
