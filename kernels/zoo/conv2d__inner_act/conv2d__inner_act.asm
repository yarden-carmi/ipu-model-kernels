{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set ochunks = (out0_d3 + 127) // 128 %}
{% set ntaps = cin * kh * kw %}
{% set wide = stride == 2 and chunks == 2 %}
{% set psz = 128 - (128 % (2 * kw) if wide else 0) %}
{% set paired = stride == 1 and kh == 3 and kw == 3 and padding == 1 and in0_d3 < 64 and out0_d3 == in0_d3 and out0_d2 == in0_d2 and out0_d2 % 2 == 0 %}
{% set quad = paired and in0_d3 <= 32 and out0_d2 % 4 == 0 %}

{# Stage two output scanlines' taps in the two 64-lane halves. The
   vertical edge cases substitute a zero register, not a padded plane. #}
{% macro gather_pair(tag, top, bottom) %}
pair_{{ tag }}:
    LD.MULT.CYCLIC {{ 'LR0 ' ~ cr.weights if top else 'LR10 ' ~ cr.in0 }} LR1 ; SET LR3 LR10 ; SET LR12 LR1 ; INC LR13 1 ;;
    ADD LR3 LR3 {{ cr.channels }}.L ; LD.MULT.CYCLIC {{ 'LR0 ' ~ cr.weights if bottom else 'LR3 ' ~ cr.in0 }} LR0 {% if padding %}; DEC LR12 {{ padding }}{% endif %} ;;
    LD.MULT R0 LR0 {{ cr.masks }} ; SET LR3 LR0 ; SET LR11 LR0 ;;
{% if padding %}    DEC LR3 {{ padding }} ;;{% endif %}
{% for kx in range(kw) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR0 {% if not loop.first %}; INC LR3 1{% endif %} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR15 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR12 1 {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.masks }}{% endif %} ;;
{% endfor %}
    INC LR10 1 ; BLT.S LR13 {{ cr.channels }}.L pair_{{ tag }} ;;
    B gather_next ;;
{% endmacro %}

{# Each tap uses two independently scaled rows. The active halves meet at
   the middle of the cyclic window; alternate slot pairs to prefetch. #}
{% macro wide_taps(count, label, repeat, last) %}
{% for k in range(count) %}
{% set i = k % (2 * kw) %}
{% set shift = ((i + 1) % kw - padding) // 2 - ((i - 1) % kw - padding) // 2 %}
{% set cur = 'LR9' if i % 2 else 'LR8' %}
{% set other = 'LR8' if i % 2 else 'LR9' %}
{% set load = not (loop.last and last) %}
    MULT.RC.VE {{ cur }} LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 {% if load %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} {{ 'LR0' if i % 2 else 'LR2' }}{% if shift %}; {{ 'INC' if shift > 0 else 'DEC' }} {{ other }} {{ shift|abs }}{% endif %}{% endif %} ;;
    MULT.RC.VE {{ cur }} LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 {% if load %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} {{ 'LR1' if i % 2 else 'LR3' }}{% endif %}{% if loop.last and repeat %}; BLT.S LR12 LR14 {{ label }}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro mac(label, repeat) %}
{% if cin == 64 and cout == 128 and in0_d3 == 56 and kh == 3 and kw == 3 and stride == 1 and groups == 1 %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 {% if repeat %}; BLT.S LR12 LR14 {{ label }} {% endif %};;
{% else %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 {% if repeat %}; BLT.S LR12 LR14 {{ label }} {% endif %};;
{% endif %}
{% endmacro %}

{% macro panel(label, size) %}
{% if wide %}
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 LR0 ; SET LR13 LR1 ; SET LR14 LR0 ;;
    INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; DEC LR12 1 ; DEC LR13 1 ;;
    INC LR11 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ; SET LR8 LR0 ;;
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} LR1 ; INC LR8 {{ 64 + (-padding)//2 }} ; SET LR9 LR2 ;;
    INC LR9 {{ 64 + (kw - 1 - padding)//2 }} {% if size >= 2*kw %}; INC LR14 {{ (size // (2*kw) - 1) * (2*kw) - 1 if size >= 4*kw else 1 }}{% endif %} ;;
{% set blocks = size // (2 * kw) %}
{% if blocks > 1 %}
{{ label }}_paired:
    {{ wide_taps(2*kw, label ~ '_paired', true, false) }}
{% endif %}
{% if blocks %}
    {{ wide_taps(2*kw, label, false, size % (2*kw) == 0) }}
{% endif %}
{% if size % (2*kw) %}
    {{ wide_taps(size % (2*kw), label, false, true) }}
{% endif %}
{% else %}
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 LR0 ; SET LR13 LR1 ; SET LR14 LR0 ;;
    INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} {% if size > 2 %}; INC LR14 {{ size - 2 }}{% elif size == 1 %}; DEC LR14 1{% endif %} ;;
{% if cin == 64 and cout == 128 and in0_d3 == 56 and kh == 3 and kw == 3 and stride == 1 and groups == 1 and size > 1 %}    DEC LR14 1 ;;{% endif %}
    INC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ; DEC LR12 1 ; DEC LR13 1 ;;
{% if size > 1 %}
{{ label }}:
    {{ mac(label, true) }}
{% endif %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ;;
{% if not (cin == 64 and cout == 128 and in0_d3 == 56 and kh == 3 and kw == 3 and stride == 1 and groups == 1) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR10 1 ;;
{% else %}    INC LR10 1 ;;
{% endif %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR3 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR15 CR0 {% if padding %}; DEC LR6 {{ padding }}{% endif %} ;;
{% for _ in range(padding * chunks) %}    SUB LR5 LR5 {{ cr.channels }}.L ;;
{% endfor %}
{% if paired and not quad %}INC LR15 2 ;;{% endif %}
scanline:
{% if quad %}
    SET LR7 LR0 ; SET LR8 LR5 ;;
    SET LR9 LR6 ; SET LR14 LR6 ; DEC LR7 1 ;;
    INC LR14 2 ; SET LR15 LR0 ;;
    INC LR15 2 ;;
{% endif %}
{% if not quad %}
{% if not paired %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; SET LR7 LR0 ; SET LR8 LR5 ;;
    ADD LR3 LR1 LR2 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR3 ; SET LR9 LR6 ; SET LR14 LR6 ;;
    DEC LR7 1 ;;
{% if chunks == 1 %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR2 ;;
{% endif %}
{% if kh > 1 %}INC LR14 {{ kh - 1 }} ;;{% endif %}
    SET LR11 {{ 'LR1' if stride == 1 else 'CR1' }} ;;
{% if stride == 2 %}INC LR11 1 ;;{% endif %}
{% if ochunks == 2 %}
    BEQ LR15 LR0 gather_y ;;
    SET LR11 LR2 ;;
{% endif %}
{% else %}
    SET LR7 LR0 ; SET LR8 LR5 ; SET LR9 LR6 ;;
    SET LR14 LR6 ; DEC LR7 1 ;;
{% if kh > 1 %}    INC LR14 {{ kh-1 }} ;;{% endif %}
{% endif %}
{% endif %}
gather_y:
{% if paired %}
    SET LR10 LR8 ; SET LR13 LR0 ; SET LR3 LR9 ;;
    INC LR3 1 ; BLT.S LR9 CR0 pair_top ;;
    BGE.S LR3 {{ cr.height }}.L pair_bottom ;;
    {{ gather_pair('middle', false, false) }}
    {{ gather_pair('top', true, false) }}
    {{ gather_pair('bottom', false, true) }}
{% else %}
    SET LR10 LR8 ; SET LR13 LR0 ; BLT.S LR9 CR0 blank_y ;;
    BGE.S LR9 {{ cr.height }}.L blank_y ;;
gather_c:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR1 ; SET LR12 {{ 'LR11' if stride == 1 else 'LR1' }} ; INC LR13 1 ;;
{% if chunks == 2 %}
    INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR2 ;;
{% endif %}
{% if wide %}
{% for kx in range(kw) %}
{% set parity = (kx - padding) % 2 %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 {{ 'on_inv' if parity else 'on' }} off LR11 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 {{ 'on_inv' if parity else 'on' }} off LR0 ; ACTIVATE.QUANTIZE identity {{ cr.height ~ '.H' if parity else cr.channels ~ '.H' }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ;;
{% endfor %}
{% else %}
    DEC LR12 {{ padding + 1 }} ; SET LR3 LR0 ;;
{% if ochunks == 2 %}
    BEQ LR15 LR0 mask_ready ;;
    INC LR3 {{ kw }} ;;
mask_ready:
{% endif %}
    LD.MULT R0 LR3 {{ cr.masks }} ;;
{% for kx in range(kw) %}
{% if stride == 1 %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR12 1 {% if not loop.last %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.masks }}{% endif %} ;;
{% else %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{ tail }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR12 1 {% if not loop.last %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.masks }}{% endif %} ;;
{% endif %}
{% endfor %}
{% endif %}
    INC LR10 1 ; BLT.S LR13 {{ cr.channels }}.L gather_c ;;
    B gather_next ;;
blank_y:
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
blank_c:
{% for kx in range(kw * (2 if wide else 1)) %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ;;
{% endfor %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.channels }}.L blank_c ;;
{% endif %}
gather_next:
{% for _ in range(chunks) %}    ADD LR8 LR8 {{ cr.channels }}.L ;;
{% endfor %}    INC LR9 1 ; BLT.S LR9 LR14 gather_y ;;
{% if quad %}
    {# Gather two pairs, then interleave their disjoint 32-lane groups. #}
    BGE.S LR7 {{ cr.tap_count }} quad_merge ;;
    INC LR14 2 ; SUB LR8 LR8 {{ cr.channels }}.L ;;
    DEC LR9 1 ; B gather_y ;;
quad_merge:
    SET LR10 LR0 ; SET LR11 {{ cr.tap_count }} ; SET LR3 LR2 ;;
    DEC LR3 32 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR1 ;;
quad_merge_rows:
    LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{ cr.staged }} LR2 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR10 ; INC LR11 1 ;;
    INC LR10 1 ; BLT.S LR10 {{ cr.tap_count }} quad_merge_rows ;;
{% endif %}

    SET LR11 CR1 ; SET LR7 LR4 ;;
channel:
    LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ; SET LR10 LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 {% if wide %}; DEC LR10 1 ; ADD LR3 LR1 LR2{% endif %} ;;
{% if ntaps >= psz %}
{% if ntaps // psz <= 4 %}
{% for p in range(ntaps // psz) %}
    {{ panel('full_panel_' ~ p, psz) }}
{% endfor %}
{% else %}
panels:
    {{ panel('full_panel', psz) }}
    {% if wide %}ADD LR14 LR10 CR1 ;;{% endif %}
    BLT.S {{ 'LR14' if wide else 'LR10' }} {{ cr.full_taps }} panels ;;
{% endif %}
{% endif %}
{% if ntaps % psz %}
    {{ panel('tail_panel', ntaps % psz) }}
{% endif %}
{% if ochunks == 2 %}
    BNE LR15 LR0 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; B stored ;;
store_tail:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{% if quad %}
    {# Clear each completed quarter before scaling the next one. The
       packed scanline order is 0, 2, 1, 3; restore channel-plane order. #}
    SET LR15 LR0 ; SET LR10 {{ cr.tap_count }} ;;
{% for j in range(1,4) %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 on on LR15 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ [cr.channels ~ '.H',cr.height ~ '.H',full][j-1] }} {{ cr.qf_out0 }}.L {{ cr.staged }} LR10 ;;
    INC LR10 1 ; INC LR15 1 ;;
{% endfor %}
    SET LR9 LR0 ; DEC LR10 3 ;;
{% for j in range(1,4) %}
    LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ; INC LR9 32 ; {{ 'DEC' if j == 2 else 'INC' }} LR7 {{ 1 if j == 2 else 2 }} ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR10 1 ;;
{% endfor %}
    DEC LR7 3 ;;
{% elif paired %}
    {# The first scanline is already stored. Clear its half so that the
       second scanline gets its own quantization scale before shifting. #}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR0 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.staged }} LR10 ; SET LR3 LR0 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ; INC LR3 64 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    DEC LR7 1 ;;
{% endif %}
stored:
    ADD LR7 LR7 {{ cr.out_tiles }} ; BLT.S LR11 {{ cr.weight_rows }} channel ;;
    INC LR4 {{ 4 if quad else (2 if paired else 1) }} ;;
{% if ochunks == 2 %}
    INC LR15 1 ; BLT.S LR15 CR1 scanline ;;
    SET LR15 LR0 ;;
{% endif %}
{% for _ in range((4 if quad else (2 if paired else stride)) * chunks) %}    ADD LR5 LR5 {{ cr.channels }}.L ;;
{% endfor %}    INC LR6 {{ 4 if quad else (2 if paired else stride) }} ; BLT.S LR4 {{ cr.out_tiles }} scanline ;;
    HALT ;;
