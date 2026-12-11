{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set tail = ds %}
{% set pitch = in0_d2 %}
{% set chunks = (pitch + 127) // 128 %}
{% set step = m % pitch %}
{% set phase = namespace(width=1) %}
{% for d in range(2, 129) if pitch % d == 0 and step % d == 0 and 128 % d == 0 %}
    {% set phase.width = d %}
{% endfor %}
{% set phase_width = phase.width %}
{% set phases = pitch // phase_width %}
{% set fast = phases <= 32 and (m // pitch + 1) * chunks <= 254 %}
{% macro store(fn, width, dst=cr.pixel_rows, ptr='LR10') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
{% macro mac(scalar, op='ACC.ADD') -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
{% macro bump(r,n) %}{% for i in range(0,n,255) %}INC {{r}} {{[255,n-i]|min}} ;;{% endfor %}{% endmacro %}
{% macro load_input() %}
    SET LR13 LR5 ; SET LR14 LR6 ;;
{% if in0_d2 > 128 %}
    {% for i in range(1, (in0_d2 + 127)//128) %}
    BLT.S LR14 {{ cr.pitch }}.L input_loaded_{{caller_id}} ;;
    DEC LR14 128 ; INC LR13 1 ;;
    {% endfor %}
{% endif %}
input_loaded_{{caller_id}}:
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR9 CR0 ;;
    SET LR7 CR0 ; SET LR14 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR15 LR12 ;;
    DEC LR4 1 ;;
tile:
    SET LR5 LR2 ; SET LR6 LR9 ; SET LR1 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if fast %}
    {# All offsets in a phase share the same carry and 128-lane row
       crossing. Resolve those at assembly time, then dispatch once. #}
    {% set caller_id = 'prime' %}{{ load_input() }}
    SET LR5 LR13 ; SET LR13 CR0 ; BEQ LR1 CR1 fast_last ;;
{% for p in range(phases - 1) %}
    INC LR13 {{ phase_width }} ;;
    BLT.S LR6 LR13 fast_phase_{{ p }} ;;
{% endfor %}
{% for p in [phases - 1] + (range(phases - 1) | list) %}
    {% set x = p * phase_width %}
    {% set y = (x + step) % pitch %}
    {% set row_delta = ((m // pitch) + (x + step) // pitch) * chunks + y // 128 - x // 128 %}
    {% set lane_delta = y % 128 - x % 128 %}
fast_phase_{{ p }}:
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 {% if row_delta %}; INC LR5 {{ row_delta }} {% endif %};;
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR1 1 ;;
    {% if row_delta %}LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %}{% if lane_delta %}{{ 'INC' if lane_delta > 0 else 'DEC' }} LR14 {{ lane_delta | abs }} ; {% endif %}BNE LR1 CR1 fast_phase_{{ y // phase_width }} ;;
    B fast_last ;;
{% endfor %}
fast_last:
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR14') }} ;;
{% else %}
    {% set caller_id = 'first' %}{{ load_input() }}
tap:
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR14') }} ; DEC LR1 1 ; BEQ LR1 CR1 finish_tile ;;
    {{ bump('LR5', (m // in0_d2) * ((in0_d2 + 127)//128)) }}
{% if m % in0_d2 %}
    {{ bump('LR6', m % in0_d2) }}
    SET LR13 CR0 ;; {{ bump('LR13', in0_d2) }}
    BLT.S LR6 LR13 no_carry ;;
    SUB LR6 LR6 LR13 ;; {{ bump('LR5', (in0_d2 + 127)//128) }}
no_carry:
{% endif %}
    {% set caller_id = 'next' %}{{ load_input() }}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B tap ;;
{% endif %}
finish_tile:
    {# Preserve precision across the lane transpose using wide-range residuals. #}
{% for part in range(5) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.copy_tail }}.L {{ cr.pixel_rows }} LR10 ;;
    {% if not loop.last %}
    LD.MULT R0 LR10 {{ cr.pixel_rows }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.copy_tail }}.L ; ACC.SUB ; INC LR10 1 ;;
    {% endif %}
{% endfor %}
    INC LR10 1 ; DEC LR15 1 ; BLT.S CR1 LR15 tile ;;
    INC LR7 1 ;;
    BEQ LR7 {{ cr.pixels }} transpose ;;
    INC LR9 1 ; SET LR13 CR0 ;; {{ bump('LR13', in0_d2) }}
    BLT.S LR9 LR13 pixel ;;
    SET LR9 CR0 ;; {{ bump('LR2', (in0_d2 + 127)//128) }} B pixel ;;
{% macro activate(store_ds) %}
    {# Average centered sub-bin samples of the same SiLU table. #}
    LD.MULT R0 LR11 {{ cr.w }} ; SET LR5 LR11 ; SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.activated }} LR1 ;;
{% for i in range(15) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.activated }} LR1 ;;
{% endfor %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.activated }} LR0 ;;
{% for i in range(16) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.activated }} LR0 {% endif %};;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ store_ds }} {{ oq }} {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% endmacro %}
{# Convert pixel-major accumulations to channel-local pairs of spatial rows. #}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(30,-1,-1) if n >= 2**bit %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;
    {% endif %}
    {% if n // (2**bit) % 2 %}INC {{r}} 1 ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{% set width = out0_d3 %}
{% macro gather(tag, count, store_ds, src, iq) %}
    SET LR14 CR0 ;;
    {% if src == cr.pixel_rows %}
    {% if count < 128 %}MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;{% endif %}
gather_{{tag}}:
    LD.MULT R0 LR5 {{ src }} ;;
    {% for part in range(5) %}
    MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR14 {{ cr.full }}.H{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ src }}{% endif %} ;;
    {% endfor %}
    DEC LR5 4 ;; ADD LR5 LR5 LR8 ;;
    INC LR14 1 ; BLT.S LR14 LR15 gather_{{tag}} ;;
    SET LR14 LR5 ;;
    {{ activate(store_ds) }}
    SET LR5 LR14 ;;
    {% else %}
    DEC LR14 1 ;;
    LD.MULT R0 LR5 {{ src }} ;;
    {% if count > 1 %}
gather_{{tag}}:
    MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; LD.MULT R0 LR5 {{ src }} ; ADD LR5 LR5 LR8 ; INC LR14 1 ; BLT.S LR14 LR15 gather_{{tag}} ;;
    {% endif %}
    MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; ACTIVATE.QUANTIZE identity {{ store_ds }} {{ oq }} {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR5 LR5 LR8 ; INC LR14 1 ;;
    {% endif %}
{% endmacro %}
{% macro strip(tag, size, src, iq, tail) %}
    {% if size >= 128 %}
    {{ number('LR15',127 if src == cr.pixel_rows else 125) }}
    {{ number('LR13',size // 128) }}
chunks_{{tag}}:
    {{ gather(tag ~ '_full',128,ds,src,iq) }}
    DEC LR13 1 ; BLT.S CR1 LR13 chunks_{{tag}} ;;
    {% endif %}
    {% if size % 128 %}
    {{ number('LR15',[0,size % 128 - (1 if src == cr.pixel_rows else 3)]|max) }}
    {% if src != cr.pixel_rows and size % 128 == 2 %}DEC LR15 1 ;;{% endif %}
    {{ gather(tag ~ '_tail',size % 128,tail,src,iq) }}
    {% endif %}
{% endmacro %}
{% macro channels(tag, src, iq, channels, base) %}
    {% set ct = (channels + 127) // 128 %}
    {{ number('LR8',ct * (5 if src == cr.pixel_rows else 1)) }}
    {{ number('LR7',channels) }}
    SET LR4 {{base}} ; SET LR6 CR0 ;;
channel_{{tag}}:
    SET LR5 LR4 ;;
    {% if out0_d2 >= 2 %}
    {{ number('LR2',out0_d2 // 2) }}
pair_{{tag}}:
    {{ strip('pair_' ~ tag,2 * width,src,iq,cr.copy_tail ~ '.H') }}
    DEC LR2 1 ; BLT.S CR1 LR2 pair_{{tag}} ;;
    {% endif %}
    {% if out0_d2 % 2 %}
    {{ strip('odd_' ~ tag,width,src,iq,cr.pitch ~ '.H') }}
    {% if (width+127)//128 < (2*width+127)//128 %}
    {{ number('LR13',(2*width+127)//128 - (width+127)//128) }}
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
pad_{{tag}}:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR13 1 ; BLT.S CR1 LR13 pad_{{tag}} ;;
    {% endif %}
    {% endif %}
    INC LR6 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 end_{{tag}} ;;
    BLT.S LR6 {{ cr.pitch }}.L channel_{{tag}} ;;
    SET LR6 CR0 ; INC LR4 {{ 5 if src == cr.pixel_rows else 1 }} ; B channel_{{tag}} ;;
end_{{tag}}:
{% endmacro %}
{# The bypass is already channel-local. Walk its eight-height groups in
   place, splitting them into the output's pairs without an intermediate. #}
{% macro copy_chunk(tag, count, width_ds) %}
    {{ number('LR15',count-1) }}
    SET LR14 CR0 ; SET LR1 CR0 ;;
    DEC LR14 1 ; INC LR1 127 ;;
copy_lane_{{tag}}:
    BNE LR5 CR0 copy_loaded_{{tag}} ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
copy_loaded_{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ;;
    INC LR5 1 ; BLT.S LR5 LR1 copy_check_{{tag}} ;;
    SET LR5 CR0 ; INC LR4 1 ;;
copy_check_{{tag}}:
    BLT.S LR14 LR15 copy_lane_{{tag}} ;;
    ACTIVATE.QUANTIZE identity {{ width_ds }} {{ oq }} {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% endmacro %}
{% macro copy_strip(tag, size, width_ds) %}
    {% if size >= 128 %}
    {{ number('LR13',size // 128) }}
copy_chunks_{{tag}}:
    {{ copy_chunk(tag ~ '_full',128,ds) }}
    DEC LR13 1 ; BLT.S CR1 LR13 copy_chunks_{{tag}} ;;
    {% endif %}
    {% if size % 128 %}
    {{ copy_chunk(tag ~ '_tail',size % 128,width_ds) }}
    {% endif %}
{% endmacro %}
{% macro copy_pairs(tag, pairs) %}
    {{ number('LR8',pairs) }}
copy_pair_{{tag}}:
    {{ copy_strip(tag,2*width,cr.copy_tail ~ '.H') }}
    DEC LR8 1 ; BLT.S CR1 LR8 copy_pair_{{tag}} ;;
{% endmacro %}
{% macro copy_channels() %}
    {{ number('LR6',in1_d1) }}
    SET LR4 LR3 ;;
copy_channel:
    {% if in1_d2 >= 8 %}
    {{ number('LR7',in1_d2 // 8) }}
copy_group:
    SET LR5 CR0 ;;
    {{ copy_pairs('group',4) }}
    {% if (8*width) % 128 %}INC LR4 1 ;;{% endif %}
    DEC LR7 1 ; BLT.S CR1 LR7 copy_group ;;
    {% endif %}
    {% if in1_d2 % 8 %}
    SET LR5 CR0 ;;
    {% if in1_d2 % 8 >= 2 %}{{ copy_pairs('last', (in1_d2 % 8)//2) }}{% endif %}
    {% if in1_d2 % 2 %}
    {{ copy_strip('odd',width,cr.pitch ~ '.H') }}
    {% if (width+127)//128 < (2*width+127)//128 %}
    {{ number('LR13',(2*width+127)//128 - (width+127)//128) }}
    MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
copy_pad:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR13 1 ; BLT.S CR1 LR13 copy_pad ;;
    {% endif %}
    {% endif %}
    {{ bump('LR4', (8*width+127)//128 - ((in1_d2%8)*width)//128) }}
    {% endif %}
    DEC LR6 1 ; BLT.S CR1 LR6 copy_channel ;;
{% endmacro %}
transpose:
    {{ number('LR9',out0_d0) }}
    SET LR10 CR0 ; SET LR3 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ;;
batch_out:
    {{ copy_channels() }}
    {{ channels('gemm',cr.pixel_rows,cr.copy_tail ~ '.L',n,'LR12') }}
    {% if out0_d0 > 1 %}
    {{ number('LR1',in1_d1 * ((in1_d2+7)//8) * ((8*width+127)//128)) }}
    ADD LR3 LR3 LR1 ;;
    {{ number('LR1',width * out0_d2 * ((n+127)//128) * 5) }}
    ADD LR12 LR12 LR1 ; DEC LR9 1 ; BLT.S CR1 LR9 batch_out ;;
    {% endif %}
    HALT ;;
