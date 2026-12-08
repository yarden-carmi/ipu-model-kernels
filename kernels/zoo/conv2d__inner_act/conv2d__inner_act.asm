{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set ochunks = (out0_d3 + 127) // 128 %}
{% set ntaps = cin * kh * kw %}
{% set wide = stride == 2 and chunks == 2 %}
{% set precise = stride == 2 and not wide %}
{% set psz = 128 - (128 % (2 * kw) if wide else 0) %}
{% set paired = stride == 1 and kh == 3 and kw == 3 and padding == 1 and in0_d3 < 64 and out0_d3 == in0_d3 and out0_d2 == in0_d2 and out0_d2 % 2 == 0 %}

{# Stage each scanline with its own scale; the cyclic read joins the halves. #}
{% macro gather_pair(tag, top, bottom) %}
pair_{{ tag }}:
    LD.MULT.CYCLIC {{ 'LR0 ' ~ cr.weights if top else 'LR10 ' ~ cr.in0 }} LR1 ; SET LR3 LR10 ; SET LR12 LR15 ; INC LR13 1 ;;
    INC LR3 1 ; LD.MULT.CYCLIC {{ 'LR0 ' ~ cr.weights if bottom else 'LR3 ' ~ cr.in0 }} LR11 ; DEC LR12 2 ;;
    SET LR3 LR11 ;;
    DEC LR3 2 ; SET LR11 {{ cr.weight_rows }} ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} ;;
{% for kx in range(kw) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.channels }}.H {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR12 1 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ qi }} {{ cr.staged }} LR2 ; INC LR2 1 ; INC LR3 1 {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }}{% endif %} ;;
{% endfor %}
    ADD LR10 LR10 {{ cr.channel_and_taps }}.L ; ADD LR11 LR1 LR1 ; BLT.S LR13 {{ cr.channels }}.L pair_{{ tag }} ;;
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

{% macro pair_mac(odd, load, branch='') %}
    MULT.RC.VE {{ 'LR9' if odd else 'LR15' }} LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1 ; INC LR12 1 {% if load %}; LD.MULT.CYCLIC LR10 {{ cr.staged }} {{ 'LR0' if odd else 'LR2' }}{% endif %} ;;
    MULT.RC.VE {{ 'LR9' if odd else 'LR15' }} LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR8 1 {% if load %}; LD.MULT.CYCLIC LR8 {{ cr.staged }} {{ 'LR1' if odd else 'LR3' }}{% endif %}{% if branch %}; BLT.S LR12 LR14 {{ branch }}{% endif %} ;;
{% endmacro %}

{% macro mac(label, repeat) %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 {% if repeat %}; BLT.S LR12 LR14 {{ label }} {% endif %};;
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
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 LR0 ; SET LR13 LR1 ;;
    INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; SET LR14 LR0 ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ; DEC LR12 1 ;;
{% if paired %}
    LD.MULT.CYCLIC LR8 {{ cr.staged }} LR1 ; DEC LR13 1 ;;
{% if size > 2 %}
    INC LR14 {{ size - (3 if size % 2 else 4) }} ;;
{{ label }}:
    {{ pair_mac(false, true) }}
    {{ pair_mac(true, true, label) }}
{% endif %}
    {{ pair_mac(false, size % 2 == 0) }}
{% if size % 2 == 0 %}    {{ pair_mac(true, false) }}{% endif %}
{% else %}
    DEC LR13 1 {% if size > 2 %}; INC LR14 {{ size - 2 }}{% elif size == 1 %}; DEC LR14 1{% endif %} ;;
{% if size > 1 %}
{{ label }}:
    {{ mac(label, true) }}
{% endif %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR10 1 ;;
{% endif %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR3 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR15 CR0 {% if padding %}; DEC LR6 {{ padding }}{% endif %} ;;
{% if padding %}    DEC LR5 {{ padding * chunks }} ;;{% endif %}
{% if paired %}INC LR15 64 ;;{% endif %}
scanline:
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
    SET LR2 {{ cr.channel_and_taps }}.H ; ADD LR11 LR1 LR1 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    DEC LR2 1 ;;
    SET LR14 LR6 ; DEC LR7 1 ;;
{% if kh > 1 %}    INC LR14 {{ kh-1 }} ;;{% endif %}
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
    DEC LR12 {{ padding + 1 }} ; SET LR3 {{ cr.weight_rows }} ;;
    INC LR3 1 ;;
{% if ochunks == 2 %}
    BEQ LR15 LR0 mask_ready ;;
    INC LR3 {{ kw }} ;;
mask_ready:
{% endif %}
    LD.MULT R0 LR3 {{ cr.weights }} ;;
{% for kx in range(kw) %}
{% if stride == 1 %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR12 1 {% if not loop.last %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.weights }}{% endif %} ;;
{% else %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{ tail }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR12 1 {% if not loop.last %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.weights }}{% endif %} ;;
{% endif %}
{% endfor %}
{% endif %}
    ADD LR10 LR10 {{ cr.channel_and_taps }}.L ; BLT.S LR13 {{ cr.channels }}.L gather_c ;;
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
    INC LR8 {{ chunks }} ; INC LR9 1 ; BLT.S LR9 LR14 gather_y ;;

    SET LR11 CR1 ; SET LR7 {{ cr.channel_and_taps }}.H ;;
    ADD LR7 LR7 LR7 ;;
    ADD LR7 LR7 LR4 ;;
{% if precise %}    ADD LR7 LR7 LR4 ;;{% endif %}
    INC LR7 1 ;;
{% if paired %}
    ADD LR2 LR1 LR1 ; SET LR9 LR15 ;;
    ADD LR3 LR2 LR1 ; ADD LR9 LR9 LR2 ;;
{% endif %}
channel:
    LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ; SET LR10 LR0 ;;
{% if paired %}    SET LR8 {{ cr.channel_and_taps }}.H ;;{% endif %}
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
     ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.staged }} LR7 ; B stored ;;
store_tail:
{% endif %}
{% if precise %}
    ACTIVATE.QUANTIZE identity {{ tail }} {{ qi }} {{ cr.staged }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ tail }} {{ qi }} {{ cr.staged }} LR7 ;;
    DEC LR7 1 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.staged }} LR7 ;;
{% endif %}
{% if paired %}
    {# The first scanline is already stored. Clear its half so that the
       second scanline gets its own quantization scale before shifting. #}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR0 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.channels }}.H {{ cr.qf_out0 }}.L {{ cr.staged }} LR8 ; INC LR7 1 ; SET LR10 {{ cr.weight_rows }} ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR2 ;;
    LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    {# Suppress the NX8 all-zero scratch row's scale-floor artifact. #}
     MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.staged }} LR7 ;;
    DEC LR7 1 ;;
{% endif %}
stored:
{% if precise %}    ADD LR7 LR7 {{ cr.out_tiles }} ;;{% endif %}
    ADD LR7 LR7 {{ cr.out_tiles }} ; BLT.S LR11 {{ cr.weight_rows }} channel ;;
    INC LR4 {{ 2 if paired else 1 }} ;;
{% if ochunks == 2 %}
    INC LR15 1 ; BLT.S LR15 CR1 scanline ;;
    SET LR15 LR0 ;;
{% endif %}
    INC LR5 {{ (2 if paired else stride) * chunks }} ; INC LR6 {{ 2 if paired else stride }} ; BLT.S LR4 {{ cr.out_tiles }} scanline ;;

{# Gather scanlines into the consumer's height-major rows, keeping each
   packed row inside one channel plane. #}
{% set pack = [1, 128 // out0_d2] | max %}
    SET LR1 {{ cr.channel_and_taps }}.H ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADD LR1 LR1 LR1 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR1 1 ; SET LR11 CR0 ;;
{% for n in range(0, cout, 255) %}
    INC LR14 {{ [255, cout-n] | min }} ;;
{% endfor %}
    INC LR11 {{ out0_d3 - 1 }} ;;
    INC LR4 {{ pack }} ;;
pack_channel:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
pack_tile:
{% for y0 in range(0, out0_d2, 128) %}
{% set rows = [128, out0_d2 - y0] | min %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ rows - 1 }} ;;
pack_column_{{ y0 }}:
    ADD LR8 LR1 LR15 ; SET LR9 CR0 ;;
{% if y0 %}
    INC LR8 {{ 128 if ochunks == 1 else 255 }} ;;
{% if ochunks == 2 %}    INC LR8 1 ;;{% endif %}
{% endif %}
{% if precise %}
    SET LR2 LR13 ; SET LR5 LR6 ;;
    INC LR5 128 ; LD.MULT R0 LR8 {{ cr.staged }} ;;
{% else %}
    LD.MULT R0 LR8 {{ cr.staged }} ;;
{% endif %}
pack_y_{{ y0 }}:
{% if precise %}
    MULT.EE LR6 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR2 {{ cr.height }}.H ; INC LR8 1 ; LD.MULT R1 LR8 {{ cr.staged }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR2 {{ cr.height }}.H ; INC LR9 1 ; BGE.S LR9 LR10 pack_column_done_{{ y0 }} ;;
    INC LR8 1 ; INC LR2 1 ; LD.MULT R0 LR8 {{ cr.staged }} ; B pack_y_{{ y0 }} ;;
{% else %}
    MULT.EE LR6 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD4 LRD2 7 ; INC LR9 1 ; BGE.S LR9 LR10 pack_column_done_{{ y0 }} ;;
    INC LR8 {{ ochunks }} ; ADDBI LRD2 1 ; LD.MULT R0 LR8 {{ cr.staged }} ; B pack_y_{{ y0 }} ;;
{% endif %}
pack_column_done_{{ y0 }}:
{% if pack > 1 %}
{% if precise %}
    INC LR2 1 ; BGE.S LR7 LR11 pack_store_{{ y0 }} ;;
    SET LR13 LR2 ;;
    SET LR3 CR0 ;;
    INC LR3 {{ out0_d2 * pack }} ;;
    BGE.S LR13 LR3 pack_store_{{ y0 }} ;;
{% else %}
    ADDBI LRD2 1 ; BGE.S LR7 LR11 pack_store_{{ y0 }} ;;
    INC LR13 1 ;;
    BGE.S LR13 LR4 pack_store_{{ y0 }} ;;
{% endif %}
    {{ 'INC' if ochunks == 1 else 'INC.MODP2' }} LR6 {{ '1' if ochunks == 1 else 'CR1 7' }} ; INC LR7 1 ;;
{% if ochunks == 2 %}
    BNE LR6 LR0 pack_column_{{ y0 }} ;;
    INC LR15 1 ;;
{% endif %}
    B pack_column_{{ y0 }} ;;
{% endif %}
pack_store_{{ y0 }}:
    LD.MULT R1 LR10 {{ cr.weights }} ; SET LR10 {{ cr.weight_rows }} ; SET LR9 CR0 ;;
    INC LR9 128 ;;
{% if not y0 and out0_d2 <= 128 and out0_d3 % pack %}
    BGE.S LR7 LR11 pack_tail_{{ y0 }} ;;
{% endif %}
    MULT.VE LR9 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.pack_store }}.{{ 'H' if y0 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
{% if not y0 and out0_d2 <= 128 and out0_d3 % pack %}
    B pack_advance_{{ y0 }} ;;
pack_tail_{{ y0 }}:
    MULT.VE LR9 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.pack_store }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
pack_advance_{{ y0 }}:
{% endif %}
    INC LR12 1 ;;
{% endfor %}
    BGE.S LR7 LR11 pack_channel_done ;;
    {{ 'INC' if ochunks == 1 else 'INC.MODP2' }} LR6 {{ '1' if ochunks == 1 else 'CR1 7' }} ; INC LR7 1 ;;
{% if ochunks == 2 %}
    BNE LR6 LR0 pack_tile ;;
    INC LR15 1 ;;
{% endif %}
    B pack_tile ;;
pack_channel_done:
{% if precise %}    ADD LR1 LR1 {{ cr.out_tiles }} ;;{% endif %}
    ADD LR1 LR1 {{ cr.out_tiles }} ; DEC LR14 1 ; BLT.S CR1 LR14 pack_channel ;;
    HALT ;;
