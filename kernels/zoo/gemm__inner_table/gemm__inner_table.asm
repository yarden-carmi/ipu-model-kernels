    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
{% set spatial = m != 1 %}
{% set samples = 512 if act_out0 == 'hardswish' else 32 %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR5 CR0 ;; INC LR5 128 ;;
{% set average = act_out0 in ['hardsigmoid', 'hardswish'] %}
{% set sq = cr.channel_config ~ '.H' if act_out0 == 'hardsigmoid' else cr.full ~ '.H' %}
{% macro increment(reg, value) %}
{% for val in range(0, value, 255) %}
    INC {{ reg }} {{ [255, value - val]|min }} ;;
{% endfor %}
{% endmacro %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 18 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    SET LR6 CR0 ;;
    {{ increment('LR6', samples) }}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ sq }} {{ cr.tmp }} LR6 ;;
{% endif %}
{% macro literal(reg, value) %}
{% for bit in range(30, -1, -1) if value >= 2 ** bit %}
{% if not loop.first %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if value // (2 ** bit) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% if spatial %}
    SET LR8 LR5 ; SET LR14 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR15 CR0 ;;
    {{ literal('LR15', in0_d0) }}
spatial_batch:
    SET LR12 CR0 ;;
{% if in0_d2 <= 255 %}
    INC LR12 {{ in0_d2 }} ;;
{% else %}
    {{ literal('LR12', in0_d2) }}
{% endif %}
spatial_group:
    SET LR1 LR11 ; LD.MULT R1 LR11 {{ cr.b }} ;;
{% for i in range(3) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.b }}{% endif %} ;;
{% endfor %}
    SET LR4 LR2 ; SET LR6 LR14 ; SET LR7 LR9 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R1 LR6 {{ cr.w }} ;;
spatial_tap:
{% for piece in range(2) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.w }} ;;
{% endfor %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.pitch }} ;;
    BEQ LR7 CR0 activate ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R1 LR6 {{ cr.w }} ; B spatial_tap ;;
{% else %}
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
    SET LR4 LR2 ; SET LR6 LR14 ; SET LR7 LR9 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; DEC LR7 1 ;;
{% macro dot(load_next) %}
{% for piece in range(2) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {% if load_next and loop.last %}; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 {% if load_next %}; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR7 1{% endif %} ;;
{% endmacro %}
    BEQ LR7 CR0 last_tap ;;
tap:
    {{ dot(true) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; BLT.S CR0 LR7 tap ;;
last_tap:
    {{ dot(false) }}
    SET LR14 LR6 ;;
{% endif %}
activate:
{% if act_out0 == 'hardsigmoid' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ sq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ sq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% elif act_out0 == 'hardswish' %}
    SET LR1 CR0 ;; INC LR1 14 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endif %}
{% if average %}
    # Average evenly spaced sub-bin samples to retain small activation values.
    SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 16 ;;
    LD.MULT R0 LR1 {{ cr.neg }} ;;
{% set vd = (cr.spatial_tail ~ '.L') if spatial else (cr.full ~ '.L') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ vd }} {{ sq }} {{ cr.tmp }} LR6 ;;
    SET LR7 CR0 ;;
    {{ increment('LR7', samples - 1) }}
activation_samples:
    INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ vd }} {{ sq }} {{ cr.tmp }} LR6 ; DEC LR7 1 ; BLT.S CR1 LR7 activation_samples ;;
    SET LR1 CR0 ;;
    {{ increment('LR1', samples) }}
    LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ sq }} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    SET LR7 CR0 ;;
    {{ increment('LR7', samples - 2) }}
activation_sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ sq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; DEC LR7 1 ; BLT.S CR1 LR7 activation_sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ sq }} ; ACC.ADD ;;
{% set activation = 'identity' %}
{% else %}
{% set activation = 'generic' %}
{% endif %}
{% macro store_tiles(fn, suffix) %}
{% if spatial %}
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.spatial_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B spatial_advance ;;
{% else %}
    SET LR6 CR0 ;; ACTIVATE.QUANTIZE {{ fn }} {{ cr.full }}.L {{ sq }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ; SET LR1 CR0 ; SET LR6 CR0 ;;
    BEQ LR14 {{ cr.weight_span }} scalar_last_{{ suffix }} ;;
    SET LR7 CR0 ;; INC LR7 128 ; B scalar_loop_{{ suffix }} ;;
scalar_last_{{ suffix }}:
    SET LR7 CR0 ;; INC LR7 {{ (n - 1) % 128 + 1 }} ;;
scalar_loop_{{ suffix }}:
    MULT.EE LR1 CR1 0 LR0 {{ cr.full }}.L {{ sq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.spatial_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR1 1 ; INC LR3 1 ; DEC LR7 1 ;; BLT.S CR0 LR7 scalar_loop_{{ suffix }} ;;
    BEQ LR14 {{ cr.weight_span }} scalar_done_{{ suffix }} ;;
    INC LR11 3 ; B tile ;;
scalar_done_{{ suffix }}:
{% if act_out0 == 'hardswish' and suffix == 'main' %}    B advance_pixel ;;{% endif %}
{% endif %}
{% endmacro %}
    {{ store_tiles(activation, 'main') }}
{% if act_out0 == 'hardswish' %}
{% if not spatial %}
advance_pixel:
{% endif %}
{% endif %}
{% if spatial %}
spatial_advance:
    INC LR3 1 ; DEC LR12 1 ;; BEQ LR12 CR0 spatial_next_batch ;;
    INC LR2 1 ; B spatial_group ;;
spatial_next_batch:
    BEQ LR3 {{ cr.weight_span }} done ;;
    DEC LR15 1 ;; BEQ LR15 CR0 spatial_next_channel ;;
    SUB LR2 LR2 {{ cr.pitch }} ;;
    INC LR2 1 ;;
    ADD LR2 LR2 LR10 ; B spatial_batch ;;
spatial_next_channel:
    INC LR8 1 ;;
    SET LR5 CR0 ;; INC LR5 255 ;; INC LR5 1 ;;
    BNE LR8 LR5 channel ;;
    DEC LR8 128 ; INC LR11 3 ; ADD LR14 LR14 LR9 ;;
    ADD LR14 LR14 LR9 ;;
    ADD LR14 LR14 LR9 ; B channel ;;
{% else %}
    {% if m != 1 %}INC LR3 1 ;{% endif %} INC LR8 1 ; DEC LR12 1 ;; BEQ LR12 CR0 next_batch ;;
    BNE LR8 {{ cr.spatial_tail }}.L pixel ;;
    SET LR8 CR0 ; INC LR2 1 ; B pixel ;;
next_batch:
    DEC LR15 1 ;; BEQ LR15 CR0 done ;;
    ADD LR13 LR13 LR10 ; B batch ;;
{% endif %}
done:
    HALT ;;
