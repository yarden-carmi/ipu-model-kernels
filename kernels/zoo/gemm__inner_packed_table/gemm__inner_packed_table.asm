    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR5 CR0 ;; INC LR5 128 ;;
{% set average = act_out0 in ['hardsigmoid', 'hardswish'] %}
{% set width = (n - 1) % 128 + 1 %}
{% set taps = [8, 128 // width] | min %}
{% set packed_tail = act_out0 == 'hardswish' and m > 1 and taps > 1 %}
{% if average %}
    SET LR1 CR0 ;; INC LR1 11 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    DEC LR1 9 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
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
    SET LR4 LR2 ; SET LR6 LR14 ; SET LR7 LR9 {% if act_out0 == 'hardswish' and m > 1 %}; BLT.S {{ cr.channel_config }}.H {{ cr.qf_out0 }}.L precise_dot{% endif %} ;;
{% if act_out0 == 'hardsigmoid' and k > 72 %}
    B split_dot ;;
{% else %}
    BNE {{ cr.qf_in0 }}.L {{ cr.full }}.H split_dot ;;
{% endif %}
{% if packed_tail %}
    # Share one weight load across as many taps as the tail width permits.
    ADD LR1 LR9 LR9 ;;
    ADD LR1 LR14 LR1 ;;
    BEQ LR1 {{ cr.weight_span }} packed_setup ;;
{% endif %}
    # E1 has enough mantissa bits for unsplit weights. Other formats
    # accumulate the high and residual rows separately.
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
{% if act_out0 == 'hardsigmoid' %}
{% if k > 72 %}
    SET LR1 CR0 ;; INC LR1 14 ; LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endif %}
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
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX {% if m > 1 %}; BLT.S {{ cr.channel_config }}.H {{ cr.qf_out0 }}.L wide_activation{% endif %} ;;
    BEQ {{ cr.qf_in0 }}.L {{ cr.full }}.H generic_store ;;
{% endif %}
{% if average %}
{% macro sampled_activation(q) %}
    # Average evenly spaced sub-bin samples to retain small activation values.
    SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 9 ;;
    LD.MULT R0 LR1 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR6 ;;
    INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ q }} {{ cr.tmp }} LR6 ;;
    DEC LR1 8 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% for i in range(2) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ q }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 {% endif %} ;;
{% endfor %}
{% endmacro %}
    {{ sampled_activation(cr.qf_out0 ~ '.L') }}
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
{% if packed_tail %}
packed_setup:
    SET LR6 {{ cr.weight_span }} ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
{% macro packed_group(count, last=false) %}
    SET LR1 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
{% for tap in range(count) %}
    MULT.RC.VE LR1 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
    {% if not loop.first %}; INC LR1 {{ width }}{% endif %}
    {% if not (last and loop.last) %}; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
    {% if not last and loop.first %}; DEC LR7 {{ taps }}{% endif %}
    {% if not last and loop.last %}; INC LR6 1{% endif %}
    {% if not last and loop.last %}; BLT.S CR0 LR7 packed_group{% endif %} ;;
{% endfor %}
{% endmacro %}
{% set last_count = (k - 1) % taps + 1 %}
{% if k > last_count %}
    DEC LR7 {{ last_count }} ;;
packed_group:
    {{ packed_group(taps) }}
{% endif %}
    {{ packed_group(last_count, true) }}
    SET LR14 {{ cr.weight_span }} ; B activate ;;
{% endif %}
{% if act_out0 == 'hardswish' and m > 1 %}
precise_dot:
    ADD LR6 LR6 {{ cr.weight_span }} ;;
    ADD LR6 LR6 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
precise_tap:
{% for digit in range(4) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;
    {% if not loop.last %}LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% else %}DEC LR7 1 ; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
{% endfor %}
    BEQ LR7 CR0 precise_done ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; B precise_tap ;;
precise_done:
    ADD LR7 LR9 LR9 ;;
    ADD LR14 LR14 LR7 ; B activate ;;
wide_activation:
    SET LR1 CR0 ;; INC LR1 127 ;; INC LR1 201 ;;
    BEQ {{ cr.qf_out0 }}.L LR1 analytic_activation ;;
    {{ sampled_activation(cr.qf_in0 ~ '.L') }}
    {{ store_tiles('identity', 'wide') }}
    B advance_pixel ;;
analytic_activation:
    # Keep input and gate residuals in the input format for the product.
    {% set sq = cr.qf_in0 ~ '.L' %}
    {% set ds = cr.full ~ '.L' %}
    SET LR1 CR0 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR0 ;;
    {% for i in range(2) %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
    {% endfor %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; SET LR4 CR0 ;;
    INC LR4 14 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.MAX ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR1 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR5 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB.FIRST ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.tmp }} LR1 ;;
    DEC LR1 1 ;;
    {% for digit in range(2) %}
    {% if digit %}INC LR1 1 ;;{% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR4 CR0 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    {% for i in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD{{ '.FIRST' if loop.first and digit == 0 else '' }} {% if not loop.last %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} {% endif %} ;;
    {% endfor %}
    {% endfor %}
    {{ store_tiles('identity', 'analytic') }}
    B advance_pixel ;;
{% endif %}
