{% set pitch = (in0_d3 + 127) // 128 %}
{% set ow = out0_d3 %}
{% set oh = out0_d2 %}
{% set pack = [2, [1, 128 // ow] | max] | min %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set paired_dw = cin == groups == cout and kh == 3 and kw == 3 and padding == 1 and pitch == 1 and ow >= 8 and ow * stride == in0_d3 and oh * stride == in0_d2 and oh % 2 == 0 and pack == 2 %}
{% set fused = stride == 2 and ow == 56 %}

{% macro step(reg, delta) %}
{% for n in range(0, delta | abs, 255) %}
    {{ 'INC' if delta > 0 else 'DEC' }} {{ reg }} {{ [255, (delta | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}

{% if paired_dw and stride == 2 and 43 <= in0_d3 <= 62 and oh % 4 == 0 %}
{# Two source rows per XMEM row. Each pixel takes a dot product against
   the preceding pair and the current pair, directly into its final lane. #}
{% macro dot_row(slot) %}
    SET LR7 CR0 ; ADD LR6 LR1 CR1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR4 ;;
    {{ step('LR7', slot * ow - 1) }}
    SET LR8 LR7 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    INC LR8 {{ ow }} ;;
dot_{{ slot }}:
    {% for digit in range(4) %}
    MULT.RC.VV {{ 'LR0' if digit < 2 else 'LR4' }} {{ 'R0' if digit % 2 == 0 else 'R1' }} 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR7 {{ ds }} ; INC LR6 1 ; LD.MULT {{ 'R1' if digit % 2 == 0 else 'R0' }} LR6 {{ cr.weights }}{% if digit == 0 %} ; INC LR7 1{% elif digit == 3 %} ; BLT.S LR7 LR8 dot_{{ slot }}{% endif %} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 128 ;;
dot_channel:
    SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
dot_group:
    LD.MULT R0 LR1 {{ cr.weights }} ; ADD LR6 LR1 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    {% for slot in range(4) %}{{ dot_row(slot) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 4 ;;
    INC LR3 1 ; BLT.S LR2 LR15 dot_group ;;
    ADD LR1 LR1 {{ cr.weight_step }} ;;
    BLT.S LR1 {{ cr.weights_end }} dot_channel ;;
    HALT ;;
{% elif paired_dw %}
{% set scratch_ds = cr.tail ~ '.H' if stride == 1 else ds %}
{% set tight = stride == 1 or in0_d3 % 16 != 0 %}
{% set repack_q = q if stride == 1 else cr.qf_out0 ~ '.L' %}
{% macro row_taps(tag, slot) %}
    ADD LR8 LR5 LR2 ; SET LR14 LR4 ; SET LR7 LR1 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1{% if slot == 1 and stride == 2 %} ; INC LR8 1{% endif %} ;;
    {% if slot == 0 %}
    BEQ LR2 CR0 tight_top ; DEC LR8 1 ;;
    {% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4 ;;
    {% for y in range(3) %}
    {% if y == 1 and slot == 0 %}tight_middle:{% endif %}
    {% for x in range(3) %}
    {% for digit in range(2) %}
    {% set end = x == 2 and digit == 1 %}
    {% set guard = end and y == 1 and slot == 1 and stride == 1 %}
    MULT.RC.VV LR14 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if digit == 0 and x == 0 %} ; DEC LR14 {{ 1 if y == 0 else 2 }}{% elif digit == 0 %} ; INC LR14 1{% endif %}{% if not (end and y == 2) %} ; {% if end %}INC LR8 1{% else %}LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1{% endif %}{% endif %}{% if guard %} ; BGE.S LR2 LR15 bottom_second{% endif %}{% if end and y == 2 %} ; ACTIVATE.QUANTIZE identity {{ scratch_ds }} {{ repack_q }} {{ cr.work }} {{ 'LR0' if slot == 0 else 'LR9' }}{% if slot == 1 %} ; ADD LR6 LR4 LR4 ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR6{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if y < 2 %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{# Keep both coefficient digits resident across the channel. Accumulate at
   input-column spacing, then pack the even columns of the two result rows. #}
{% macro vector_row(tag, slot) %}
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ADD LR8 LR5 LR2 ; SET LR9 CR1{% if slot == 1 %} ; SET LR14 LR4{% endif %} ;;
    {# At stride two the first row's last source is the second row's first. #}
    MULT.EE LR4 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; SET LR6 CR0 ; SET LR7 LR4{% if slot == 1 and stride == 2 %} ; INC LR8 1{% endif %} ;;
    {% if slot == 0 or stride == 1 %}
    {% if slot == 0 %}BEQ LR2 CR0 top_{{tag}} ; DEC LR8 1 ; SET LR14 LR4 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4 ;;
    {% else %}LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4 ;;{% endif %}
    {% endif %}
    {% for y in range(3) %}
     {% for tap in range(3) %}
      MULT.RC.VE LR14 LR6 0 {{ 'LR9' if tap == 0 else 'LR0' }} {{ ds }} {{ q }} ; ACC.ADD ; {{ ('DEC LR14 ' ~ (2 if y else 1)) if tap == 0 else 'INC LR14 1' }} ; INC LR6 1 ; INC LR7 1 ;;
      {% set guarded = stride == 1 and slot == 1 and y == 1 and tap == 2 %}
      MULT.RC.VE LR14 LR7 0 {{ 'LR9' if tap == 0 else 'LR0' }} {{ ds }} {{ q }} ; ACC.ADD{% if tap == 1 %} ; INC LR8 1{% endif %}{% if guarded %} ; BGE.S LR2 LR15 bottom_second{% elif tap == 2 and y < 2 %} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4{% endif %}{% if tap == 2 and y == 2 %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ scratch_ds }} {{ cr.qf_out0 }}.L {{ cr.work }} {{ 'LR0' if slot == 0 else 'LR9' }}{% if slot == 1 %} ; ADD LR6 LR4 LR4 ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR6{% endif %}{% endif %} ;;
      {% if guarded %}LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4 ;;{% endif %}
    {% endfor %}
    {% if y == 0 and slot == 0 %}
     middle_{{tag}}:
     {% endif %}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    INC LR4 128 ; SET LR5 CR0 ; SET LR3 CR0 ;;
    {% if fused %}DEC LR3 1 ;;{% endif %}
vector_channels:
    {% if tight %}
    SET LR2 CR0 ; SET LR9 CR1 ;;
    {% else %}
    LD.MULT R0 LR1 {{ cr.weights }} ; ADD LR6 LR1 CR1 ; SET LR2 CR0 ;;
    LD.MULT R1 LR6 {{ cr.weights }} ;;
    {% endif %}
vector_pairs:
    {% if tight %}
    {{ row_taps('first', 0) }}
    {{ row_taps('second', 1) }}
    {% else %}
    {{ vector_row('first', 0) }}
    {{ vector_row('second', 1) }}
    {% endif %}
pack_pair:
    MULT.RC.VE LR6 CR1 0 LR0 {{ ds }} {{ repack_q }} ; ACC.STRIDE 64 {{ 'on' if stride == 2 else 'off' }} off LR0 ; LD.MULT.CYCLIC LR9 {{ cr.work }} LR4{% if stride == 2 and ow >= 32 and ow < 64 and ow % 8 == 0 %} ; INC LR14 {{ 2 * (64 - ow) - 1 }} ; SET LR8 CR1{% endif %} ;;
    {% if stride == 2 and ow >= 32 and ow < 64 and ow % 8 == 0 %}
    {# The first stride writes lanes 0..63. Place the aligned suffix of
       the second row at 64, then patch its prefix over the first row's tail. #}
    MULT.RC.VE LR14 CR1 0 LR0 {{ ds }} {{ repack_q }} ; ACC.STRIDE 64 on off LR8 ; INC LR8 1 ;;
    {% for block in range((64 - ow) // 8) %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ ds }} {{ repack_q }} ; ACC.RESHAPE LRD10 LRD12 0{% if not loop.first %} ; ADDBI LRD10 16 ; ADDBI LRD12 8{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 4{% if fused %} ; INC LR3 1 ; BLT.S LR2 LR15 vector_pairs{% endif %}{% endif %} ;;
    {% endfor %}
    {% if ow < 56 %}ADDBI LRD10 {{ 256 - (56 - ow) * 2 }} ; ADDBI LRD12 {{ 256 - (56 - ow) }} ;;{% endif %}
    {% else %}
    {% for block in range((ow + 7) // 8) %}
    {% set advance = (ow % 8 if loop.last and ow % 8 else 8) %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ ds }} {{ repack_q }} ; ACC.RESHAPE LRD10 LRD12 {{ 8 - advance if not loop.first else 0 }}{% if not loop.first %} ; ADDBI LRD10 {{ stride * advance }} ; ADDBI LRD12 {{ advance }}{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 {{ stride * 2 }}{% endif %} ;;
    {% endfor %}
    {% if ow > 8 %}ADDBI LRD10 {{ 256 - (ow - 8) * stride }} ; ADDBI LRD12 {{ 256 - (ow - 8) }} ;;{% endif %}
    {% endif %}
    {% if not fused %}INC LR3 1 ; BLT.S LR2 {{ cr.width }} vector_pairs ;;{% endif %}
    ADD LR1 LR1 {{ cr.weight_step }} ; ADD LR5 LR5 {{ cr.plane }} ;;
    BLT.S LR1 {{ cr.weights_end }} vector_channels ;;
    HALT ;;
{% if tight %}
tight_top:
    INC LR14 1 ; INC LR8 1 ; INC LR7 5 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ; B tight_middle ;;
{% else %}
top_first:
    INC LR14 1 ;;
    INC LR6 3 ; INC LR7 3 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4 ; B middle_first ;;
{% endif %}
{% if stride == 1 %}
bottom_second:
    ACTIVATE.QUANTIZE identity {{ scratch_ds }} {{ repack_q }} {{ cr.work }} LR9 ; ADD LR6 LR4 LR4 ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR6 ; B pack_pair ;;
{% endif %}
{% else %}
{# A source window advances sixteen columns at a time. The coefficient
   rows encode each output phase within that window, including stride. #}
{% macro horizontal(tag, first, end, dest) %}
{% for chunk in range((end * stride + 127) // 128) %}
{% set lo = [first, chunk * 128 // stride] | max %}
{% set hi = [end, (chunk + 1) * 128 // stride] | min %}
{% if lo < hi %}
    {% set limit = ((in0_d3 - 1) // 16) * (16 // stride) %}
    {% set period = 16 // stride %}
    {% set cut = limit - period if (in0_d3 - 1) % 16 < [0, kw - 1 - padding] | max else limit %}
    {% for edge, begin, finish, sum_ds in [(0, 0, cut, ds), (1, cut, limit, cr.edge_ds ~ '.L'), (2, limit, limit + period, cr.full ~ '.H'), (3, limit + period, end, cr.edge_ds ~ '.H')] %}
    {% set start = [lo, begin] | max %}
    {% set stop = [hi, finish] | min %}
    {% if start < stop %}
    {% set name = tag ~ '_' ~ chunk ~ '_' ~ edge %}
    SET LR9 LR8 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    {{ step('LR12', dest + start - first - 1) }}
    SET LR13 LR12 ;;
    {{ step('LR13', stop - start) }}
    {% if padding and lo * stride - padding < chunk * 128 %}
    {% if chunk > 0 and chunk <= pitch %}
    {{ step('LR9', chunk - 1) }}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    {% endif %}
    {% endif %}
    SET LR9 LR8 ; INC LR11 128 ;;
    {{ step('LR9', chunk) }}
    {% if chunk < pitch %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ;;
    {% endif %}
    {% if (hi - 1) * stride + kw - 1 - padding >= (chunk + 1) * 128 %}
    INC LR9 1 ; INC LR11 128 ;;
    {% if chunk + 1 < pitch %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ;;
    {% endif %}
    {% endif %}
    SET LR11 CR0 ; SET LR9 LR6 ;;
    {% if (stop - start) % period == 0 %}
    {# Keep one window in the cyclic registers. Stream both coefficient
       digits through R0, loading the next digit in the multiply word. #}
    INC LR11 {{ 109 + start * stride - chunk * 128 }} ; LD.MULT R0 LR6 {{ cr.weights }} ;;
block_{{ name }}:
    {% for digit in range(2 * period) %}
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR12 {{ sum_ds }}{% if digit % 2 == 0 %} ; INC LR12 1{% endif %}{% if loop.first %} ; INC LR11 16 ; ADD LR10 LR6 CR1{% elif not loop.last %} ; INC LR10 1{% endif %} ; LD.MULT R0 {{ 'LR6' if loop.last else 'LR10' }} {{ cr.weights }}{% if loop.last %} ; BLT.S LR12 LR13 block_{{ name }}{% endif %} ;;
    {% endfor %}
    {% else %}
    INC LR11 {{ 125 + start * stride - chunk * 128 }} ; INC LR9 {{ 32 // stride }} ;;
block_{{ name }}:
    SET LR10 LR6 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
phase_{{ name }}:
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR12 {{ sum_ds }} ; INC LR12 1 ; INC LR10 1 ; LD.MULT R1 LR10 {{ cr.weights }} ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR12 {{ sum_ds }} ; INC LR10 1 ; BGE.S LR12 LR13 end_{{ name }} ;;
    LD.MULT R0 LR10 {{ cr.weights }} ; BLT.S LR10 LR9 phase_{{ name }} ;;
    INC LR11 16 ; B block_{{ name }} ;;
end_{{ name }}:
    NOP ;;
    {% endif %}
    {% endif %}
    {% endfor %}
{% endif %}
{% endfor %}
{% endmacro %}

{% macro accumulate(tag, b, slot) %}
    SET LR14 LR5 ; SET LR6 LR1 ;;
    INC LR6 2 ;;
channels_{{ tag }}:
    SET LR7 LR2 ;;
    {{ step('LR7', slot * stride - padding) }}
    ADD LR8 LR14 LR7 ;;
    {% for _ in range(pitch - 1) %}ADD LR8 LR8 LR7 ;;{% endfor %}
    {% for ky in range(kh) %}
    BLT.S LR7 CR0 skip_{{ tag }}_{{ ky }} ;;
    BGE.S LR7 {{ cr.width }} skip_{{ tag }}_{{ ky }} ;;
    {{ horizontal(tag ~ '_' ~ ky, b * 128, [ow, (b + 1) * 128] | min, slot * ow) }}
skip_{{ tag }}_{{ ky }}:
    INC LR6 32 ; INC LR7 1 ; INC LR8 {{ pitch }} ;;
    {% endfor %}
    ADD LR14 LR14 {{ cr.plane }} ; ADD LR9 LR5 {{ cr.group_plane }} ;;
    BLT.S LR14 LR9 channels_{{ tag }} ;;
{% endmacro %}

{% macro chunk(b) %}
    LD.MULT R0 LR1 {{ cr.weights }} ; SET LR10 LR1 ;;
    INC LR10 1 ; LD.MULT R1 LR10 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    MULT.EE LR10 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    {{ accumulate('first_' ~ b, b, 0) }}
    {% if pack == 2 %}
    {% if oh % 2 %}
    SET LR9 CR0 ;;
    {{ step('LR9', (oh - 1) * stride) }}
    BGE.S LR2 LR9 tail_{{ b }} ;;
    {% endif %}
    {{ accumulate('second_' ~ b, b, 1) }}
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == (ow - 1) // 128 else ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    {% if pack == 2 and oh % 2 %}
    B stored_{{ b }} ;;
tail_{{ b }}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored_{{ b }}:
    {% endif %}
    INC LR3 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR1 1 ;;
    SET LR5 CR0 ; SET LR15 CR0 ;;
channel:
    SET LR2 CR0 ;;
rows:
    {% for b in range((ow + 127) // 128) %}
    {{ chunk(b) }}
    {% endfor %}
    SET LR9 CR0 ;;
    {{ step('LR9', oh * stride) }}
    INC LR2 {{ stride * pack }} ;;
    BLT.S LR2 LR9 rows ;;
    ADD LR1 LR1 {{ cr.weight_step }} ; INC LR15 1 ;;
    BLT.S LR15 LR4 same_group ;;
    SET LR15 CR0 ; ADD LR5 LR5 {{ cr.group_plane }} ;;
same_group:
    BLT.S LR1 {{ cr.weights_end }} channel ;;
    HALT ;;
{% endif %}
