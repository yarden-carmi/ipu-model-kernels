{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.masks ~ '.L' %}
{% set tail = cr.masks ~ '.H' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set ochunks = (out0_d3 + 127) // 128 %}
{% set edge = in0_d3 % 128 != 0 %}
{% set precise = stride == 2 %}
{% macro word(reg, bytes) %}
    SET {{ reg }} CR0 ;;
{% for byte in bytes %}
{% if not loop.first %}
{% for bit in range(8) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if byte %}    INC {{ reg }} {{ byte }} ;;
{% endif %}
{% endfor %}
{% endmacro %}

{% macro number(reg, n) %}
    {{ word(reg, [n // 65536, n // 256 % 256, n % 256] if n >= 65536 else ([n // 256, n % 256] if n >= 256 else [n])) }}
{% endmacro %}

{% macro gather_taps(ky, source) %}
    {% set slot = 'LR14' if source == 0 else 'LR6' %}
    SET LR13 LR10 ; SET LR8 LR14 {% if chunks == 2 %}; SET LR4 LR6{% endif %} ;;
    LD.MULT.CYCLIC LR13 {{ cr.edge if edge and source == chunks-1 else cr.in0 }} {{ slot }} {% if source or edge and chunks == 1 %}; INC LR13 {{ source + (2 if edge and source == chunks-1 else 0) }}{% endif %} ; SET LR15 CR0 ;;
    DEC LR15 {{ kw }} ;;
{% if chunks == 2 %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} {{ 'LR6' if source == 0 else 'LR14' }} ;;
{% endif %}
{% if padding + 1 %}
    DEC LR8 {{ padding + 1 }} {% if chunks == 2 %}; DEC LR4 {{ padding + 1 }}{% endif %} ;;
{% endif %}
gather_x_{{ ky }}_{{ source }}:
    MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ; INC LR8 1 ; SET LR13 LR0 ;;
{% if chunks == 2 %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR9 ; INC LR4 1 ;;
{% else %}
    MULT.RC.VE LR14 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR9 ;;
{% endif %}
    MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ qi }} ; AGG.MAX.FIRST LR13 {{ full }} ; INC LR13 126 ;;
    MULT.RC.VE {{ slot }} {{ cr.row_reset }} 0 LR0 {{ full }} {{ qi }} ; AGG.MAX.FIRST LR13 {{ full }} ; INC LR13 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.edge }} LR5 ; INC LR15 1 ;;
    INC LR5 1 ; BLT.S LR15 CR0 gather_x_{{ ky }}_{{ source }} ;;
{% endmacro %}

{% macro gather() %}
    {{ number('LR3', in0_d2 * chunks * cin + 2) }}
    {{ number('LR7', cin) }}
    SET LR5 LR3 ; SET LR12 LR2 ; SET LR14 LR0 ;;
    INC LR14 128 ; SET LR9 CR1 {% if chunks == 2 %}; ADD LR12 LR2 LR2{% endif %} ;;
    INC LR9 1 ;;
{% if chunks == 2 %}
    SET LR6 LR14 ;;
    INC LR6 128 ;;
    SET LR13 LR6 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR13 ; INC LR13 128 ;;
{% else %}
    SET LR13 LR14 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR13 ; INC LR13 128 ;;
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
gather_ci:
    SET LR11 LR2 ; SET LR10 LR12 ;;
{% for ky in range(kh) %}
    BLT.S LR11 CR0 gather_skip_{{ ky }} ;;
    BGE.S LR11 {{ cr.input_h }}.L gather_skip_{{ ky }} ;;
{% for src in range(chunks) %}
    {{ gather_taps(ky, src) }}
{% endfor %}
    B gather_next_{{ ky }} ;;
gather_skip_{{ ky }}:
    INC LR5 {{ kw * chunks }} ;;
gather_next_{{ ky }}:
    INC LR11 1 ; INC LR10 {{ chunks }} ;;
{% endfor %}
    ADD LR12 LR12 {{ cr.stepc }} ; DEC LR7 1 ;;
    BLT.S CR0 LR7 gather_ci ;;
{% endmacro %}

{# Stream the two coefficient digits as before, now broadcasting a
   coefficient over the spatial lanes of the output channel's row. #}
{% macro vertical(ky) %}
{% if stride == 2 %}
    BLT.S LR11 CR0 omit_y_{{ ky }} ;;
    BGE.S LR11 {{ cr.input_h }}.L omit_y_{{ ky }} ;;
{% for src in range(chunks) %}
{% if src %}
    DEC LR8 {{ kw }} ; DEC LR9 {{ kw }} ;;
{% endif %}
    LD.MULT.CYCLIC LR12 {{ cr.edge }} LR14 ;;
{% if precise %}
{% for kx in range(kw) %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ;;
    MULT.RC.VE LR14 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.edge }} LR14 ;;
{% endfor %}
    SET LR13 LR5 ; DEC LR12 {{ kw }} ; DEC LR8 {{ kw }} ;;
    LD.MULT R0 LR13 {{ cr.weights }} ; DEC LR13 1 ; SET LR10 LR0 ;;
    LD.MULT.CYCLIC LR12 {{ cr.edge }} LR14 ;;
{% for kx in range(kw) %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; INC LR12 1 {% if not loop.last %}; LD.MULT.CYCLIC LR12 {{ cr.edge }} LR14{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR13 {{ cr.weights }} ; DEC LR13 2 ;;
{% else %}
{% for kx in range(kw) %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ;;
    MULT.RC.VE LR14 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ; INC LR12 1 {% if not loop.last %}; LD.MULT.CYCLIC LR12 {{ cr.edge }} LR14{% endif %} ;;
{% endfor %}
{% endif %}
{% endfor %}
    B next_y_{{ ky }} ;;
omit_y_{{ ky }}:
    INC LR8 {{ kw }} ; INC LR9 {{ kw }} ; INC LR12 {{ kw * chunks }} ;;
next_y_{{ ky }}:
    INC LR11 1 ;;
{% else %}
    BLT.S LR11 CR0 omit_y_{{ ky }} ; SET LR10 LR12 ;;
    BGE.S LR11 {{ cr.input_h }}.L omit_y_{{ ky }} ;;
{% if ky * chunks %}
    INC LR10 {{ ky * chunks }} ;;
{% endif %}
{% if chunks == 2 %}    ADD LR10 LR10 LR6 ;;{% endif %}
{% if chunks == 2 %}
    BNE LR6 CR0 right_{{ ky }} ; SET LR13 LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ; INC LR13 {{ 3 if edge else 1 }} ;;
    LD.MULT.CYCLIC LR13 {{ cr.edge if edge else cr.in0 }} LR14 ; INC LR14 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; DEC LR14 128 ; B taps_{{ ky }} ;;
right_{{ ky }}:
    LD.MULT.CYCLIC LR10 {{ cr.edge if edge else cr.in0 }} LR14 {% if edge %}; INC LR10 2{% endif %} ; DEC LR13 1 ;;
    INC LR14 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR14 ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ; DEC LR14 128 ;;
taps_{{ ky }}:
{% else %}
    LD.MULT.CYCLIC LR10 {{ cr.edge if edge else cr.in0 }} LR14 {% if edge %}; INC LR10 2{% endif %} ;;
{% endif %}
{% if padding %}
    DEC LR14 {{ padding }} ;;
{% endif %}
{% for kx in range(kw) %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 {% if not loop.first %}; INC LR14 1{% endif %} ;;
    MULT.RC.VE LR14 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 {% if loop.last and chunks == 1 and kw == 3 and padding == 1 %}; INC LR11 1{% endif %} ;;
{% endfor %}
    B next_y_{{ ky }} {% if chunks == 1 and kw == 3 and padding == 1 %}; DEC LR14 1{% endif %} ;;
omit_y_{{ ky }}:
    INC LR8 {{ kw }} ; INC LR9 {{ kw }} {% if chunks == 1 and kw == 3 and padding == 1 %}; INC LR11 1{% endif %} ;;
next_y_{{ ky }}:
{% if not (chunks == 1 and kw == 3 and padding == 1) %}
    INC LR11 1 ; SET LR14 LR0 ;;
    INC LR14 128 ;;
{% endif %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if edge %}
    SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR10 {{ chunks - 1 if chunks > 1 else 1 }} ; INC LR14 2 ;;
{% if chunks == 1 %}    DEC LR10 1 ;;
{% else %}    INC LR14 1 ;;
{% endif %}
clean_tail:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.input_h }}.H {{ qi }} {{ cr.edge }} LR14 ;;
    INC LR10 {{ chunks }} ; INC LR14 {{ chunks }} ;;
    BLT.S LR10 LR13 clean_tail ;;
{% endif %}
    SET LR3 CR0 ;;
{% if padding %}
    DEC LR2 {{ padding }} ; DEC LR3 {{ padding * chunks }} ;;
{% endif %}
output_y:
{% if stride == 2 %}
    {{ gather() }}
{% endif %}
    SET LR4 CR1 ; SET LR15 CR0 ;;
channel:
    SET LR6 CR0 ;;
block:
    SET LR5 LR4 ; SET LR12 LR3 ; SET LR7 CR0 ;;
{% if precise %}    DEC LR6 1 ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
{% if precise %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    INC LR14 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR14 ;;
    DEC LR14 128 ;;
{% if stride == 1 and chunks == 1 and kh == 3 and kw == 3 and padding == 1 %}
    BLT.S LR2 CR0 ci ; SET LR10 {{ cr.input_h }}.L ;;
    DEC LR10 2 ;;
    BGE.S LR2 LR10 ci ;;
    SET LR11 {{ cr.channels }}.L ;;
    DEC LR11 1 ;;
ci_interior:
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR8 LR0 ; SET LR9 LR14 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; SET LR10 LR12 ; DEC LR8 1 ;;
    INC LR5 1 ; DEC LR9 1 ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.edge }} LR14 ; INC LR10 1 ;;
{% for ky in range(3) %}
{% for kx in range(3) %}
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; {{ 'INC' if kx else 'DEC' }} LR14 1 {% if ky == 2 and kx == 2 %}; ADD LR12 LR12 {{ cr.stepc }}{% endif %} ;;
    MULT.RC.VE LR14 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 {% if kx == 2 and ky == 2 %}; INC LR7 1{% endif %} ;;
{% if kx == 2 %}    DEC LR14 1 {% if ky < 2 %}; LD.MULT.CYCLIC LR10 {{ cr.edge }} LR14 ; INC LR10 1 {% else %}; BLT.S LR7 {{ cr.channels }}.L ci_interior {% endif %} ;;{% endif %}
{% endfor %}
{% endfor %}
    B ci_done ;;
{% endif %}
ci:
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR8 LR0 ; SET LR9 LR14 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; SET LR11 LR2 ; DEC LR8 1 ;;
    INC LR5 {{ 2 if precise else 1 }} ; DEC LR9 1 ;;
{% for ky in range(kh) %}
    {{ vertical(ky) }}
{% endfor %}
    {% if stride == 1 %}ADD LR12 LR12 {{ cr.stepc }} ;{% endif %} INC LR7 1 ;;
    BLT.S LR7 {{ cr.channels }}.L ci ;;
ci_done:
{% if stride == 1 and ochunks == 2 %}
    BEQ LR6 CR1 last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR6 1 ; B block ;;
last_chunk:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    SET LR4 LR5 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.channels }}.H channel ;;
    ADD LR3 LR3 {{ cr.group_step }} ; SET LR15 CR0 ; BLT.S LR4 {{ cr.weight_end }} channel ;;
    {% if stride == 1 %}SUB LR3 LR3 {{ cr.row_reset }} ;{% endif %} INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.end_y }}.L output_y ;;
    HALT ;;
