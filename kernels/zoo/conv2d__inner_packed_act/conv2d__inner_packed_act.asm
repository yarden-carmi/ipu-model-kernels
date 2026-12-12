{% set ip = 128 // in0_d3 %}
{% set cap = [out0_d2, 128 // out0_d3] | min %}
{% set op = (cap if out0_d2 % cap == 0 else 1) - (1 if out0_d3 == 32 and out0_d2 % 4 == 0 and out0_d1 <= 96 else 0) %}
{% set span = 1 + (ip + 1) // ip %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set reuse = stride == 1 and cin == groups == cout and ip == op and ip > 1 and in0_d2 == out0_d2 and out0_d2 % op == 0 %}
{% set fused = reuse and ip >= 4 and in0_d3 == out0_d3 %}
{% set wide = stride == 2 and cin == groups == cout and ip == 1 and op == 2 and in0_d2 >= 4 and in0_d2 % 4 == 0 and out0_d3 % 8 == 0 %}

{% if wide %}
{# Compute full scanlines and pack their even columns. The first scanline
   of each channel has no upper halo. The lower halo stays in bounds. #}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro scan(first, dest) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR5 LR8 ; SUB LR6 LR3 LR9 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {% if not first %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR8 ;{% endif %} ADD LR13 LR3 LR9 ;;
    {% for ky in range(1 if first else 0, 3) %}
    {% for kx in range(3) %}
    {% set tap = 1 + 3 * ky + kx %}
    MULT.RC.VE LR7 LR5 0 {{ 'LR9' if kx == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; {% if kx == 0 %} SUB LR7 {{ ['LR8', 'LR0', 'LR10'][ky] }} LR9 {% else %} INC LR7 1 {% endif %}; {% if ky == (1 if first else 0) and kx == 0 %} DEC LR5 {{ 128 - tap }} ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 {% else %} DEC LR5 127 {% endif %} ;;
    MULT.RC.VE LR7 LR5 0 {{ 'LR9' if kx == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 128 {% if ky == 2 and kx == 2 %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.last }} {{ dest }} ; INC LR3 2 {% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro pair(first) %}
    {{ scan(first, 'LR0') }}
    {{ scan(false, 'LR9') }}
    LD.MULT.CYCLIC LR0 {{ cr.last }} LR0 ; SET LR12 {{ cr.v12 }} ; SET LR13 {{ cr.v13 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR9 {{ cr.last }} LR0 ; SET LR14 {{ cr.v14 }} ; SET LR15 {{ cr.v15 }} ;;
    {% for k in range(out0_d3 // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD12 LRD14 0 {% if k %}; ADDBI LRD12 16 ; ADDBI LRD14 8 {% endif %}{% if loop.last %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 {% endif %} ;;
    {% endfor %}
    INC LR1 1 {% if not first %}; BLT.S LR3 LR4 wide_pair {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.stepc }} ; SET LR8 CR0 ;;
    INC LR8 128 ; SET LR9 CR1 ; SET LR11 CR0 ;;
    ADD LR10 LR8 LR8 ; DEC LR2 1 ;;
wide_channel:
    LD.MULT R0 LR2 {{ cr.weights }} ; INC LR2 1 ;;
    LD.MULT R1 LR2 {{ cr.weights }} ; INC LR2 1 ;;
    {{ pair(true) }}
    BGE.S LR3 LR4 wide_end ;;
wide_pair:
    {{ pair(false) }}
wide_end:
    ADD LR4 LR4 {{ cr.stepc }} ; BLT.S LR1 {{ cr.total }} wide_channel ;;
    HALT ;;
{% elif fused and in0_d3 == 28 %}
{# Ping-pong the upper and lower horizontal partials. Each pack's
   partial is formed once and supplies both its own output and a halo.
   The outer taps use only their leading digit: their partials are
   rounded to the input format before reuse. Retain both digits for
   the middle taps, which accumulate directly into the final output. #}
{% macro taps(ky, start, first, dest=none, preload=false, next=false) %}
    {% if not preload %}INC LR10 {{ 2 + 6 * ky }} ; {{ 'DEC' if start < 0 else 'INC' }} LR9 {{ start | abs }} ; LD.MULT R0 LR10 {{ cr.weights }} {% if next %}; INC LR14 4 {% endif %} ;;{% endif %}
    {% set digits = [0,1,2,3,4,5] if ky == 1 else [0,2,4] %}
    {% for t in digits %}
    MULT.RC.VV LR9 R0 4 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if first and t == 0 %}.FIRST{% endif %} {% if t in (2,4) %}; INC LR9 1 {% endif %}{% if not loop.last %}; INC LR10 {{ digits[loop.index] - t }} ; LD.MULT R0 LR10 {{ cr.weights }} {% elif dest %}; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.last }} {{ dest }} {% if ky == 0 %}; BEQ LR3 LR4 load_bias ; ADD LR7 LR3 CR1 ; SUB LR12 LR15 LR11 {% elif next %}; LD.MULT R0 LR2 {{ cr.weights }} ; ADD LR10 LR2 CR1 ; B bias_ready {% endif %}{% elif preload %}; LD.MULT.CYCLIC LR11 {{ cr.last }} LR8 ; SET LR10 CR0 ; SET LR7 LR3 ; BEQ LR3 LR1 no_prev_add {% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
     SET LR8 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ; LD.MASK LR0 {{ cr.v12 }} ;;
    INC LR8 128 ; SET LR15 CR1 ;;
    INC LR15 1 ; ADD LR5 LR8 LR8 ;;
    ADD LR6 LR5 LR8 ;;
shift_channel:
    SET LR1 LR3 ; INC LR4 {{ in0_d2 // 4 - 1 }} ; SET LR11 CR0 ;;
    SET LR13 CR0 ;;
     INC LR13 4 ; SET LR9 LR5 ; SET LR10 LR2 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR5 ;;
     {{ taps(2, -3, true, 'LR13') }}
shift_pack:
     LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR6 ; SET LR10 LR2 ; SET LR9 LR5 ;;
     {{ taps(0, 1, true, 'LR11') }}
     LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR5 ; SET LR9 LR5 ; SET LR14 LR12 ; SET LR10 LR2 ;;
     {{ taps(2, -3, true, 'LR14', next=true) }}
load_bias:
     LD.MULT R0 LR2 {{ cr.weights }} ; ADD LR10 LR2 CR1 ;;
bias_ready:
    MULT.VE LR0 CR1 4 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.weights }} ; ADD LR9 LR5 LR8 ;;
    MULT.VE LR0 CR1 4 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 7 ; DEC LR9 1 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    {{ taps(1, -1, false, preload=true) }}
    {# Masks 0–3 select the previous, current-upper, current-lower and
       next partials. The upper read wraps, so it needs both slots. #}
     LD.MULT.CYCLIC LR12 {{ cr.last }} LR0 ; INC LR10 82 ;;
     MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
no_prev_add:
     SET LR9 CR0 ; LD.MULT.CYCLIC LR11 {{ cr.last }} LR0 ;;
     MULT.RC.VE LR9 CR1 1 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 98 ; LD.MULT.CYCLIC LR13 {{ cr.last }} LR0 ;;
     MULT.RC.VE LR9 CR1 2 LR0 {{ full }} {{ qi }} ; ACC.ADD ; DEC LR9 68 ; BEQ LR3 LR4 no_next_add ;;
     LD.MULT.CYCLIC LR14 {{ cr.last }} LR8 ; SET LR13 LR14 ;;
     MULT.RC.VE LR9 CR1 3 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 16 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; B shift_pack ; INC LR3 1 ; SET LR11 LR12 ;;
no_next_add:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR3 1 ;;
     SET LR4 LR3 ; ADD LR2 LR2 {{ cr.v15 }} ; BLT.S LR3 {{ cr.total }} shift_channel ;;
    HALT ;;
{% elif fused %}
{# Slide the three packed rows through the cyclic slots. Interior lines
   share one aligned window and one continuous coefficient stream. #}
{% set extent = ((in0_d3 + 15) // 16) * 16 %}
{% set top_start = ((ip - 1) * in0_d3 // 16) * 16 %}
{% set zero_row = ip * out0_d3 + 8 %}
{% macro fused_dot(tag, window, advance=0) %}
dot_{{ tag }}:
    MULT.RC.VV {{ window }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} ; BLT.S LR12 LR7 dot_{{ tag }} ;;
    MULT.RC.VV {{ window }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 {% if advance %}; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR7 {{ advance }}{% else %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
fused_channel:
    SET LR4 LR3 ; SET LR15 LR2 ; SET LR6 LR8 ;;
    INC LR4 {{ in0_d2 // ip - 1 }} ; INC LR15 {{ zero_row }} ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR15 {{ cr.weights }} LR0 ; INC LR9 {{ top_start }} ; SET LR14 LR8 ; SET LR5 LR8 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR6 ; INC LR14 128 ; INC LR5 {{ extent }} ;;
fused_pack:
    SET LR10 LR3 ; SET LR11 LR2 ; BGE.S LR3 LR4 fused_bottom ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ; B fused_after_bottom ;;
fused_bottom:
    LD.MULT.CYCLIC LR15 {{ cr.weights }} LR14 ;;
fused_after_bottom:
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 CR0 ; SET LR7 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; DEC LR12 1 ; INC LR7 {{ out0_d3 - 3 }} ;;
    MULT.VE LR8 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} ;;
    {{ fused_dot('top', 'LR9', (ip - 2) * out0_d3) }}
    {{ fused_dot('middle', 'LR6', out0_d3) }}
    {{ fused_dot('bottom', 'LR5') }}
    INC.MODP2 LR9 LR8 9 ; INC.MODP2 LR6 LR8 9 ; INC.MODP2 LR5 LR8 9 ;;
    INC.MODP2 LR14 LR8 9 ; BLT.S LR3 LR4 fused_pack ; INC LR3 1 ;;
    ADD LR2 LR2 {{ cr.v15 }} ; BLT.S LR3 {{ cr.total }} fused_channel ;;
    HALT ;;
{% elif stride == 2 and ip == 2 and cin == groups == cout and in0_d2 == 2 * out0_d2 and out0_d2 % op == 0 %}
{# Each output scanline uses the previous and current two-line input
   packs. The tap phase never changes. Keep the current pack for the
   next scanline by alternating two cyclic slots. #}
{% macro dots(tag, slot) %}
{{ tag }}:
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} ;;
    MULT.RC.VV {{ slot }} R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} ; BLT.S LR12 LR8 {{ tag }} ;;
{% endmacro %}
{% macro line(tag, ds=none) %}
    SET LR12 LR7 ; SET LR8 LR7 ; SET LR11 LR5 ;;
    INC LR8 {{ out0_d3 }} ; BGE.S LR3 LR4 prev_{{ tag }} ; ADD LR11 LR11 {{ cr.v14 }} ;;
    {# Skip the upper source on the first scanline. #}
    INC LR11 {{ 2 * out0_d3 }} ; LD.MULT R0 LR11 {{ cr.weights }} ;;
    B current_{{ tag }} ;;
prev_{{ tag }}:
    LD.MULT R0 LR11 {{ cr.weights }} ;;
    {{ dots('upper_' ~ tag, 'LR6') }}
current_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR9 ; SET LR12 LR7 ;;
    {{ dots('lower_' ~ tag, 'LR9') }}
    SET LR6 LR9 ; SUB LR9 LR10 LR9 ; SET LR7 LR8 {% if ds %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% endif %} ;;
    INC LR3 1 {% if ds %}; INC LR1 1{% endif %} ;;
{% endmacro %}
{% macro packed_rows(tag, count, ds) %}
    SET LR7 CR0 ; SET LR11 LR2 ; LD.MULT R0 LR11 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; DEC LR7 1 ;;
    MULT.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% for j in range(count) %}{{ line(tag ~ j, ds if loop.last else none) }}{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
s2_channel:
    SET LR4 LR3 ; SET LR9 CR0 ; SET LR5 LR2 ;;
    INC LR4 1 ; INC LR5 2 ; INC LR13 {{ out0_d2 // op }} ;;
s2_pack:
    {{ packed_rows('s2body', op, cr.tail) }}
    BLT.S LR1 LR13 s2_pack ;;
    ADD LR2 LR2 {{ cr.v15 }} ; BLT.S LR1 {{ cr.total }} s2_channel ;;
    HALT ;;
{% else %}
{# Each coefficient row is a horizontal stencil on one packed source row.
   Aggregate it straight into its final output pixel, without quantizing partials. #}
{% macro source(tag, s, slot='LR0', single=false) %}
    BLT.S LR9 CR0 skip_{{ tag }}_{{ s }} ;;
    {% if reuse %}
    BGE.S LR9 {{ cr.stepc }} skip_{{ tag }}_{{ s }} ;;
    {% else %}
    ADD LR12 LR10 LR9 ; BGE.S LR9 {{ cr.stepc }} skip_{{ tag }}_{{ s }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    {% endif %}
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 LR7 ;;
    {% if single %}DEC LR8 1 ;;{% endif %}
x_{{ tag }}_{{ s }}:
    {% if single %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; INC LR11 2 ; LD.MULT R0 LR11 {{ cr.weights }} ; BLT.S LR12 LR8 x_{{ tag }}_{{ s }} ;;
    {% else %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    MULT.RC.VV {{ slot }} R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; BLT.S LR12 LR8 x_{{ tag }}_{{ s }} ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    {% endif %}
    {% if single %}INC LR8 1 ;;{% endif %}
    {% if s + 1 < span %}INC LR9 1 ; B after_{{ tag }}_{{ s }} ;;{% else %}
    B after_{{ tag }}_{{ s }} ;;
    {% endif %}
skip_{{ tag }}_{{ s }}:
    INC LR11 {{ out0_d3 }} {% if s + 1 < span %}; INC LR9 1{% endif %} ;;
    INC LR11 {{ out0_d3 }} ;;
after_{{ tag }}_{{ s }}:
{% endmacro %}

{% macro pixel_row(tag, lane) %}
    {% if reuse %}
    {% set j = lane // out0_d3 %}
    {% set p = (j - 1) % ip %}
    SET LR7 CR0 ; SET LR11 LR2 ; SET LR9 LR4 ;;
    INC LR11 2 {% if j %}; INC LR9 1{% endif %} ;;
    {% for i in range(p) %}ADD LR11 LR11 {{ cr.v14 }} ;;{% endfor %}
    {% else %}
    SET LR7 CR0 ; SET LR10 LR3 ; SET LR11 LR5 ;;
    {% endif %}
    {% if lane %}INC LR7 {{ lane - 1 }}{% else %}DEC LR7 1{% endif %} ;;
    SET LR8 LR7 ;;
    INC LR8 {{ out0_d3 }} ;;
ci_{{ tag }}:
    {% if reuse %}
    {% for s in range(1 + (p + 2) // ip) %}
    {{ source(tag, s, ['LR6', 'LR0', 'LR14'][(1 if j else 0) + s], (j == 0 and s == 0) or (j == ip - 1 and s == 1)) }}
    {% endfor %}
    {% else %}
    SET LR9 LR4 ;;
    {% for s in range(span) %}{{ source(tag, s) }}{% endfor %}
    {% if cin > groups %}
    ADD LR10 LR10 {{ cr.stepc }} ;;
    BLT.S LR10 LR14 ci_{{ tag }} ;;
    {% endif %}
    {% if stride // ip %}INC LR4 {{ stride // ip }} ;;{% endif %}
    {% if stride % ip %}
    INC LR6 {{ stride % ip }} ; ADD LR5 LR5 {{ cr.v14 }} ;;
    {% if stride % ip == 2 %}ADD LR5 LR5 {{ cr.v14 }} ;;{% endif %}
    SET LR12 CR0 ;;
    INC LR12 {{ ip }} ;;
    BLT.S LR6 LR12 phase_ok_{{ tag }} ;;
    INC LR4 1 ; DEC LR6 {{ ip }} ;;
    {% for i in range(ip) %}SUB LR5 LR5 {{ cr.v14 }} ;;{% endfor %}
phase_ok_{{ tag }}:
    {% endif %}
    {% endif %}
{% endmacro %}

{% macro output(tag, count, ds) %}
    {% if reuse %}
    {# Keep the three packed rows resident across all output phases. #}
    ADD LR10 LR3 LR4 ; SET LR9 LR4 ; BLT.S LR4 CR0 prev_done_{{ tag }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR6 ;;
prev_done_{{ tag }}:
    INC LR10 1 ; INC LR9 2 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BGE.S LR9 {{ cr.stepc }} next_done_{{ tag }} ;;
    INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ;;
next_done_{{ tag }}:
    {% endif %}
    LD.MULT R0 LR2 {{ cr.weights }} ; ADD LR12 LR2 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R1 LR12 {{ cr.weights }} ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    MULT.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% for j in range(count) %}{{ pixel_row(tag ~ j, j * out0_d3) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 {% if reuse %}; INC LR4 1{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    {% if reuse %}
    SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR6 128 ; INC LR14 255 ;;
    INC LR14 1 ;;
    {% endif %}
channel:
    {% if cin > groups %}ADD LR14 LR3 {{ cr.v12 }} ;;{% endif %}
    {% if reuse %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    {% else %}
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR5 LR2 ;;
    DEC LR4 1 ; INC LR6 {{ ip - 1 }} ; INC LR5 2 ;;
    {% for p in range(ip - 1) %}ADD LR5 LR5 {{ cr.v14 }} ;;{% endfor %}
    {% endif %}
    {% set rows = (out0_d2 + op - 1) // op %}
    {% if rows > 1 or out0_d2 % op == 0 %}
    INC LR13 {{ out0_d2 // op }} ;;
packed:
    {{ output('body', op, cr.tail) }}
    BLT.S LR1 LR13 packed ;;
    {% endif %}
    {% if out0_d2 % op %}
    {{ output('tail', out0_d2 % op, cr.last) }}
    INC LR13 1 ;;
    {% endif %}
    ADD LR2 LR2 {{ cr.v15 }} ; INC LR15 1 ; BGE.S LR1 {{ cr.total }} done ;;
    BLT.S LR15 {{ cr.v13 }} channel ;;
    ADD LR3 LR3 {{ cr.v12 }} ; SET LR15 CR0 ; B channel ;;
done:
    HALT ;;
{% endif %}
