{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set tiles = (n + 127) // 128 %}
{% set stride = tiles * out0_d2 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endif %}
    {% if (value // 2**bit) % 2 %} INC {{ reg }} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
{% macro mac(op='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; {{ op }} {{ extra }} ;;
{% endmacro %}
{% macro store(fn, suffix) %}
    BEQ LR6 {{ cr.weight_end }} last_tile_{{ suffix }} ;;
    ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last_tile_{{ suffix }}:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.store_ds }}.L {{ oq }} {{ cr.out0 }} LR3 ; B advance ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 LR12 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; DEC LR6 1 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ; SET LR11 LR9 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} ; {% if not loop.last %}LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1{% else %}LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR7 CR0{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% for i in range((k + 253)//255) %}
    DEC LR7 {{ [255, k - 1 - 255*i]|min }} ;;
{% endfor %}
{% macro dot(label, precise) %}
{{ label }}:
{% if precise %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1') }}
{% endif %}
    {{ mac(extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1 ; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; INC LR7 1' ~ (' ; BEQ LR7 CR0 last_' ~ label if k > 1 else '')) }}
{% if k > 1 %}
    {{ mac(extra='; LD.MULT R0 LR11 ' ~ cr.in0 ~ ('' if precise else ' ; INC LR6 1')) }}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; B {{ label }} ;;
last_{{ label }}:
{% endif %}
    {{ mac(extra='' if precise else '; INC LR6 1') }}
{% endmacro %}
{% if act_out0 == 'hardswish' %}
    # Use the third residual only on the finer interpolation path.
    BEQ {{ oq }} {{ cr.full }}.H precise_tap ;;
    {{ dot('tap', false) }}
    B activate ;;
    {{ dot('precise_tap', true) }}
activate:
{% else %}
    {{ dot('tap', true) }}
{% endif %}
{% if act_out0 == 'silu' %}
    {% set samples = 8 %}
    SET LR4 CR0 ;; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% for i in range(samples - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endfor %}
    SET LR4 CR0 ;; INC LR4 23 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %} ;;
    {% endfor %}
{% elif act_out0 == 'hardswish' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    BNE {{ oq }} {{ cr.full }}.H direct_swish ;;
    # Centered samples interpolate the table for finer output formats.
    SET LR4 CR1 ; SET LR1 CR0 ;;
    LD.MULT R0 LR4 {{ cr.neg }} ;;
{% for i in range(32) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.first %}; INC LR1 1{% endif %} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 {% if loop.first %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }}{% endif %} ;;
{% endfor %}
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    {{ store('identity', 'interpolated') }}
direct_swish:
{% elif act_out0 != 'silu' %}
    LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
    SET LR4 CR0 ;; INC LR4 3 ;; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endif %}
{% set fn = 'identity' if act_out0 == 'silu' else 'generic' %}
    {{ store(fn, 'direct') }}
advance:
    INC LR2 1 ; DEC LR15 1 ; INC LR8 1 ;;
    BEQ LR2 LR13 next_batch ;;
{% if out0_d3 > 1 %}
    BEQ LR15 CR0 row_end ;;
    {{ number('LR4', stride - tiles + 1) }}
    ADD LR3 LR3 LR4 ;;
{% if in0_d3 > 128 %}
    BNE LR8 {{ cr.store_ds }}.H pixel ;;
    SET LR8 CR0 ; INC LR9 1 ;;
{% endif %}
    B pixel ;;
row_end:
    {% if stride * (out0_d3 - 1) > 1 %}
    {{ number('LR4', stride * (out0_d3 - 1) - 1) }}
    SUB LR3 LR3 LR4 ;;
    {% endif %}
{% else %}
    INC LR3 1 ;;
{% endif %}
    SET LR15 LR12 ;;
{% if in0_d3 <= 128 %}
    BNE LR8 {{ cr.store_ds }}.H pixel ;;
{% endif %}
    SET LR8 CR0 ; INC LR9 1 ; B pixel ;;
next_batch:
    ADD LR9 LR9 {{ cr.batch_skip }} ; INC LR3 1 ; SET LR2 CR0 ;;
    INC LR9 1 ; SET LR15 LR12 ; SET LR8 CR0 ;;
    BLT.S LR9 LR14 pixel ;;
    HALT ;;
