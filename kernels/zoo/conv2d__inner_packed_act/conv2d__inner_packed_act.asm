{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.full ~ '.H' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set ochunks = (out0_d3 + 127) // 128 %}
{% set ntaps = cin * kh * kw %}
{% set wide = stride == 2 and chunks == 2 %}
{% set psz = 128 - (128 % (2 * kw) if wide else 0) %}
{% set ipack = 32 < in0_d3 <= 64 %}
{% set depth_packed = ipack and groups == cin and groups == cout %}
{% set paired = not ipack and stride == 1 and kh == 3 and kw == 3 and padding == 1 and in0_d3 < 64 and out0_d3 == in0_d3 and out0_d2 == in0_d2 and out0_d2 % 2 == 0 %}
{% set packed = out0_d3 == 28 %}
{% set dst = cr.staged if packed else cr.out0 %}
{% set scan_qf = cr.qf_out0 ~ '.L' %}

{# Stage two output scanlines' taps in the two 64-lane halves. The
   vertical edge cases substitute a zero register, not a padded plane. #}
{% macro gather_pair(tag, top, bottom) %}
pair_{{ tag }}:
    LD.MULT.CYCLIC {{ 'LR0 ' ~ cr.weights if top else 'LR10 ' ~ cr.in0 }} LR1 ; SET LR3 LR10 ; SET LR12 LR1 ; INC LR13 1 ;;
    INC LR3 1 ; LD.MULT.CYCLIC {{ 'LR0 ' ~ cr.weights if bottom else 'LR3 ' ~ cr.in0 }} LR0 {% if padding %}; DEC LR12 {{ padding }}{% endif %} ;;
    LD.MULT R0 LR0 {{ cr.masks }} ; SET LR3 LR0 ; SET LR11 LR0 ;;
{% if padding %}    DEC LR3 {{ padding }} ;;{% endif %}
{% for kx in range(kw) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR0 {% if not loop.first %}; INC LR3 1{% endif %} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR15 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR12 1 {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.masks }}{% endif %} ;;
{% endfor %}
    ADD LR10 LR10 {{ cr.scan_steps }}.H ; BLT.S LR13 {{ cr.channels }}.L pair_{{ tag }} ;;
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
    DEC LR13 1 {% if size > 2 %}; INC LR14 {{ size - 2 }}{% elif size == 1 %}; DEC LR14 1{% endif %} ;;
{% if size > 1 %}
{{ label }}:
    {{ mac(label, true) }}
{% endif %}
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR10 1 ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR3 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 {% if packed %}; SET LR4 {{ cr.full_taps }}.H{% endif %} ;;
    SET LR15 CR0 {% if padding %}; DEC LR6 {{ padding }}{% endif %} ;;
{% if padding %}    DEC LR5 {{ (padding + 1) // 2 if ipack else padding * chunks }} ;;
{% endif %}
{% if paired %}INC LR15 2 ;;{% endif %}
scanline:
{% if not paired %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; SET LR7 LR0 ; SET LR8 LR5 ;;
    {% if not ipack %}ADD LR3 LR1 LR2 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR3 ;{% endif %} SET LR9 LR6 ; SET LR14 LR6 ;;
    DEC LR7 1 ;;
{% if chunks == 1 and not ipack %}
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
{% if ipack %}
    SET LR11 LR0 ;;
    INC.MODP2 LR11 LR9 1 ;;
    BZ LR11 input_half_ready ;;
    {# The second scanline starts at width, not at a legal cyclic
       window boundary. Extract it with explicit lane addresses. #}
    MULT.RC.VE LR1 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR3 {{ cr.reshape_lanes }} ; SET LR15 {{ cr.reshape_lanes }} ;;
    ADDBI LRD2 {{ in0_d3 }} ;;
{% for block in range((in0_d3 + 3) // 4) %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD2 LRD14 4 ;;
{% if not loop.last %}
    ADDBI LRD2 4 ; ADDBI LRD14 4 ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.staged }} LR7 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.staged }} LR1 ; SET LR14 LR6 ;;
    DEC LR7 1 ;;
{% if kh > 1 %}    INC LR14 {{ kh - 1 }} ;;{% endif %}
input_half_ready:
    SET LR12 LR1 ;;
{% endif %}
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
    ADD LR10 LR10 {{ cr.scan_steps }}.H ; BLT.S LR13 {{ cr.channels }}.L gather_c ;;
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
{% if ipack %}
    SET LR3 LR0 ;;
    INC.MODP2 LR3 LR9 1 ;;
    ADD LR8 LR8 LR3 ; INC LR9 1 ; BLT.S LR9 LR14 gather_y ;;
{% else %}
    INC LR8 {{ chunks }} ; INC LR9 1 ; BLT.S LR9 LR14 gather_y ;;
{% endif %}

    SET LR11 CR1 ; SET LR7 LR4 {% if depth_packed %}; SET LR8 LR0{% endif %} ;;
channel:
    LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ; SET LR10 LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 {% if wide %}; DEC LR10 1 ; ADD LR3 LR1 LR2{% endif %} ;;
{% if depth_packed %}
    {# Gather order is tap row, input channel, tap column. Each
       depthwise output visits just its own horizontal tap runs. #}
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR10 LR8 ; SET LR12 LR0 ;;
    INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; SET LR13 LR1 ;;
    INC LR11 1 ; DEC LR12 1 ; DEC LR13 1 ;;
{% for ky in range(kh) %}
{% for kx in range(kw) %}
    LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ; INC LR10 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 {% if loop.last and ky + 1 < kh %}; ADD LR10 LR10 {{ cr.full_taps }}.L{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR8 {{ kw }} ;;
{% else %}
{% if ntaps >= psz %}
{% if ntaps // psz <= 4 %}
{% for p in range(ntaps // psz) %}
    {{ panel('full_panel_' ~ p, psz) }}
{% endfor %}
{% else %}
panels:
    {{ panel('full_panel', psz) }}
    {% if wide %}ADD LR14 LR10 CR1 ;;{% endif %}
    BLT.S {{ 'LR14' if wide else 'LR10' }} {{ cr.full_taps }}{{ '.L' if packed else '' }} panels ;;
{% endif %}
{% endif %}
{% if ntaps % psz %}
    {{ panel('tail_panel', ntaps % psz) }}
{% endif %}
{% endif %}
{% if ochunks == 2 %}
    BNE LR15 LR0 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ dst }} LR7 ; B stored ;;
store_tail:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ scan_qf }} {{ dst }} LR7 ;;
{% if paired %}
    {# The first scanline is already stored. Clear its half so that the
       second scanline gets its own quantization scale before shifting. #}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 off on LR0 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.staged }} LR10 ; SET LR3 LR0 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.staged }} LR0 ; INC LR3 64 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ dst }} LR7 ;;
    DEC LR7 1 ;;
{% endif %}
stored:
    ADD LR7 LR7 {{ cr.scan_steps }}.L ; BLT.S LR11 {{ cr.weight_rows }} channel ;;
    INC LR4 {{ 2 if paired else 1 }} ;;
{% if ochunks == 2 %}
    INC LR15 1 ; BLT.S LR15 CR1 scanline ;;
    SET LR15 LR0 ;;
{% endif %}
{% if ipack and stride == 1 %}
    SET LR3 LR0 ;;
    INC.MODP2 LR3 LR6 1 ;;
    ADD LR5 LR5 LR3 ;;
{% else %}
    INC LR5 {{ 1 if ipack else (2 if paired else stride) * chunks }} ;;
{% endif %}
{% if packed %}    SUB LR3 LR4 {{ cr.full_taps }}.H ;;
{% endif %}
    INC LR6 {{ 2 if paired else stride }} ; BLT.S {{ 'LR3' if packed else 'LR4' }} {{ cr.scan_steps }}.L scanline ;;

{% if packed %}
{# Pack nine 28-lane scanlines into two physical rows. The fifth
   scanline straddles the boundary; keep its cyclic row loaded. #}
{% macro pack_row(half, count) %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ scan_qf }} ; ACC.ADD.FIRST ; SET LR5 {{ cr.reshape_lanes }} ;;
{% for i in range(count) %}
{% set x = (half * 128 + i * 4) % out0_d3 %}
{% if loop.first or x == 0 %}
    BGE.S LR8 LR9 flush_{{ half }} ;;
{% if x == 0 %}
    LD.MULT.CYCLIC LR8 {{ cr.staged }} LR0 ; SET LR3 {{ cr.reshape_lanes }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ scan_qf }} ; ACC.RESHAPE LRD2 LRD4 4 {% if x + 4 == out0_d3 %}; INC LR8 1{% endif %} ;;
{% if not loop.last %}    ADDBI LRD2 4 ; ADDBI LRD4 4 ;;
{% endif %}
{% endfor %}
flush_{{ half }}:
{% if (0 < out0_d2 % 9 <= 4 and half == 0) or (out0_d2 % 9 > 4 and half == 1) %}
    BLT.S LR8 LR9 full_half_{{ half }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.channels }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; B stored_half_{{ half }} ;;
full_half_{{ half }}:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.height ~ '.H' if half else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
stored_half_{{ half }}:
    INC LR10 1 ;;
{% endmacro %}
    SUB LR7 LR7 LR3 ; SET LR10 CR0 ;;
    INC LR7 {{ 2 if paired else 1 }} ;;
    SET LR8 {{ cr.full_taps }}.H ; SET LR9 {{ cr.full_taps }}.H ;;
pack_channel:
    ADD LR9 LR9 {{ cr.scan_steps }}.L ;;
pack_group:
    {{ pack_row(0, 32) }}
    {# Advance the source list across the split, not the row pointer. #}
    ADDBI LRD2 4 ; BGE.S LR8 LR9 pack_empty_half ;;
    {{ pack_row(1, 31) }}
    BLT.S LR8 LR9 pack_group ;;
    B pack_channel_end ;;
pack_empty_half:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.qf_in0 }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
pack_channel_end:
    BLT.S LR9 LR7 pack_channel ;;
{% endif %}
    HALT ;;
