{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro at(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% if n %}INC {{ reg }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro scalar(op='ADD',first=false,imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro mac(slot,first=false) %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
 {% set slots = ['LR0','LR3','LR4'] %}
 {% set compact = in0_d0 == 1 and channels % 128 == 0 %}
 {% set scaled = compact and channels == 512 %}
 {% set sum_scale = cr.half if scaled else 'CR1' %}
{% macro load_parts(n,count=3) %}
 {{ at('LR1',n) }}
 {% for slot in slots[:count] %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }}{% if not loop.first %} ; INC LR1 1{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro encode(reg,pieces,ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% endfor %}
{% endmacro %}
{% macro save(n,pieces=2) %}
 {{ at('LR1',n) }}{{ encode('LR1',pieces) }}
{% endmacro %}
{% macro average(residual=true) %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if channels == 384 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% if channels != 384 %}MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;{% endif %}
 {% if channels != 384 or residual %}MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;{% endif %}
 {% if channels != 384 %}MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;{% endif %}
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
  {% set direct = in0_d0 == 1 and out0_d0 == 1 and rows % 8 == 4 and channels % 128 == 0 %}
  {% if direct %}
  {# Gather eight adjacent logical rows, 16 consecutive channels per
     scratch row. Dispatch once per tile; the 32-phase ring handles
     input carries and resumes after each scratch store using labels.
     Lane 124 needs a second load and scatter for the upper four rows. #}
  {% set rem = rows % 128 %}
  {% macro split_second(target='') %}
  MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD14 LRD8 4 ; SET LR15 LR14 ; SET LR9 LR2{% if rows // 128 %} ; INC LR5 {{ rows // 128 }}{% endif %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% if target %} ; B {{ target }}{% endif %} ;;
  {% endmacro %}
  {% macro dispatch(lo,hi) %}
  {% if hi - lo == 1 %}
  B eight_first_{{ lo * 8 }} ;;
  {% else %}
  {% set mid = (hi + lo) // 2 %}
  SET LR9 CR0 ;; INC LR9 {{ mid * 8 }} ;; BLT.S LR4 LR9 eight_dispatch_{{ mid }} ;;
  {{ dispatch(mid,hi) }}
  eight_dispatch_{{ mid }}:
  {{ dispatch(lo,mid) }}
  {% endif %}
  {% endmacro %}
  SET LR4 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
  DEC LR11 1 ; DEC LR12 1 ; SET LR6 CR0 ;;
  INC LR6 {{ channels // 16 - 2 }} ; SET LR10 CR0 ;;
  eight_tile:
  SET LR5 LR11 ;;
  INC LR5 {{ 4 * (channels // 128) }} ;;
  BEQ LR5 LR12 eight_tail ;;
  SET LR5 LR7 ; SET LR8 CR0 ; SET LR9 CR0 ;;
  DEC LR8 1 ; INC LR9 {{ 128 - rem }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
  SET LR2 LR13 ; SET LR0 LR14 ; SET LR15 LR4 ;;
  ADDBI LRD2 2 ; ADDBI LRD0 4 ; INC.MODP2 LR15 LR9 7 ;;
  SET LR1 LR14 ; SET LR3 LR13 ;;
  ADDB LRD0 LR15 ;;
  {{ dispatch(0,16) }}
  {% for entry in range(16) %}
  {% set lane = entry * 8 %}
  {% set prev = (lane - rem) % 128 %}
  {% set next = (lane + rem) % 128 %}
  {% set bump = rows // 128 + (lane + rem) // 128 %}
  eight_store_{{ lane }}:
  ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR8 ; INC LR8 1 ; ADDBI LRD2 -60 ; BEQ LR8 LR6 eight_unpack ;;
  eight_first_{{ lane }}:
  MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD0 {{ lane - prev }}{% if bump %} ; INC LR5 {{ bump }}{% endif %} ; LD.MULT R0 LR5 {{ cr.in0 }} ; B eight_gather_{{ next }} ;;
  {% endfor %}
  eight_split_end:
  {{ split_second('eight_store_' ~ ((124 + rem) % 128)) }}
  {% for phase in range(32) %}
  {% set lane = (phase * rem) % 128 %}
  {% set prev = ((phase - 1) * rem) % 128 %}
  {% set next = (lane + rem) % 128 %}
  {% set cross = lane == 124 %}
  {% set bump = 1 if cross else rows // 128 + (lane + rem) // 128 %}
  eight_gather_{{ lane }}:
  MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 {{ 4 if cross else 0 }} ; ADDBI LRD0 {{ lane - prev }} ; ADDBI LRD2 4{% if bump %} ; INC LR5 {{ bump }}{% endif %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% if phase % 2 %} ; BEQ LR3 {{ cr.phase_limit }} {{ 'eight_split_end' if cross else 'eight_store_' ~ next }}{% endif %} ;;
  {% if cross %}
  {{ split_second() }}
  {% endif %}
  {% if loop.last %}B eight_gather_0 ;;{% endif %}
  {% endfor %}

  {# Remove the low and middle row bits, stitching four channel
     slices into a 64-channel pair. Remove the final bit at output. #}
  eight_unpack:
  SET LR9 LR8 ;;
  {% for pair in range(4) %}
  SET LR5 CR0 ; SET LR0 CR0 ;;
  DEC LR0 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
  eight_pair_{{ pair }}:
  {% for part in range(4) %}
  MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.STRIDE 64 {{ 'on_inv' if pair % 2 else 'on' }} {{ 'on_inv' if pair // 2 else 'on' }} LR0 ; INC LR0 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }}{% if part == 3 %} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR9 ; BLT.S LR5 LR8 eight_pair_{{ pair }}{% endif %} ;;
  {% endfor %}
  {% endfor %}
  {% for row in range(8) %}
  {% if row == 4 %}BEQ LR11 LR12 eight_done ;;{% endif %}
  SET LR5 LR8 ; SET LR0 CR0 ;;
  INC LR5 {{ 1 + (row % 4) * (channels // 64) }} ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
  SET LR9 LR5 ;; INC LR9 {{ channels // 64 - 1 }} ;;
  eight_row_{{ row }}:
  {% for part in range(2) %}
  MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.STRIDE 64 {{ 'on_inv' if row >= 4 else 'on' }} off LR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }}{% if part == 0 %} ; SET LR0 CR0{% else %} ; INC LR0 2 ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR11 ; BLT.S LR5 LR9 eight_row_{{ row }}{% endif %} ;;
  {% endfor %}
  {% endfor %}
  SET LR15 CR0 ;;
  INC LR15 128 ; INC LR4 8 ;;
  BLT.S LR4 LR15 eight_next ;;
  SET LR4 CR0 ; INC LR7 1 ;;
  eight_next:
  BLT.S LR11 LR12 eight_tile ;;
  B eight_done ;;
  {# The final four rows cannot use the eight-row speculative loads. #}
  eight_tail:
  SET LR5 LR7 ; SET LR8 LR4 ; SET LR10 CR0 ;;
  SET LR9 CR0 ; INC LR10 128 ;;
  INC LR9 {{ channels // 128 }} ;;
  eight_tail_chunk:
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
  SET LR3 CR0 ; SET LR6 LR10 ;;
  eight_tail_channel:
  LD.MULT R0 LR5 {{ cr.in0 }} ;;
  MULT.EE LR8 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; DEC LR6 1 ;;
  ADDBI LRD2 1 ; BEQ LR6 CR0 eight_tail_store ;;
  eight_tail_advance:
  {% if rows // 128 %}INC LR5 {{ rows // 128 }} ;{% endif %} INC LR8 {{ rem }} ;;
  BLT.S LR8 LR10 eight_tail_channel ;;
  SUB LR8 LR8 LR10 ; INC LR5 1 ; B eight_tail_channel ;;
  eight_tail_store:
  INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR11 ;;
  SET LR6 LR10 ; SET LR2 CR0 ; SET LR3 CR0 ;;
  DEC LR9 1 ;;
  BNE LR9 CR0 eight_tail_advance ;;
  INC LR4 1 ; BLT.S LR11 LR12 eight_tail ;;
  B eight_done ;;
  eight_done:
  INC LR12 1 ;;
  {% elif in0_d0 == 1 and out0_d0 == 1 and rows % 4 == 0 and channels % 128 == 0 %}
 {% set phased = rows % 8 == 4 %}
 {# Transpose four adjacent view rows together. The input stride is a
    multiple of four, so all four lanes always share a memory row. #}
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
 SET LR10 CR0 ;; INC LR10 128 ;;
 {% if phased %}
 DEC LR11 1 ; DEC LR12 1 ;;
 SET LR6 CR0 ;;
 {% for offset in range(0, rows // 4, 255) %}
 INC LR6 {{ [255, rows // 4 - offset] | min }} ;;
 {% endfor %}
 {% endif %}
tile_gather:
 SET LR5 LR7 ; SET LR4 LR8 ; SET LR9 CR0 ;;
 {% if phased %}
 SET LR10 CR0 ; SET LR1 LR14 ; SET LR3 LR13 ;;
 ADDBI LRD0 {{ 128 - rows % 128 }} ;;
 SET LR13 LR1 ; SET LR1 LR14 ;;
 ADDB LRD0 LR8 ;;
 {% endif %}
tile_group:
 {% if phased %}
 {# The four streams are separated by 32 channels, so their lane
    indices coincide. Decide the carry on the third stream and issue
    the next input load on the fourth; advance the lane on reentry. #}
 SET LR0 LR5 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADD LR4 LR5 LR6 ; LD.MULT R0 LR4 {{ cr.in0 }} ; B tile_channel_second ;;
tile_channel:
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADDB LRD0 LR4 ; ADD LR4 LR5 LR6 ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADDBI LRD2 -29 ;;
tile_channel_second:
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADD LR0 LR4 LR6 ; LD.MULT R0 LR0 {{ cr.in0 }} ; ADDBI LRD2 1 ; SET LR4 CR0 ;;
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADD LR0 LR0 LR6 ; LD.MULT R0 LR0 {{ cr.in0 }} ; ADDBI LRD2 31 ; DEC LR4 {{ 128 - rows % 128 }} ; BLT.S LR1 LR13 tile_phase_no_carry ;;
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADDBI LRD2 1 ; INC LR5 {{ rows // 128 + 1 }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR3 {{ cr.phase_limit }} tile_channel ;;
 B tile_group_store ;;
tile_phase_no_carry:
 MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADDBI LRD2 1 ; INC LR5 {{ rows // 128 }} ; INC LR4 128 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR3 {{ cr.phase_limit }} tile_channel ;;
tile_group_store:
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR9 ; ADDBI LRD2 -61 ; ADDB LRD0 LR4 ; SET LR4 LR9 ;;
 INC.MODP2 LR4 CR1 2 ; INC LR9 1 ;;
 BNE LR4 CR0 tile_group ;;
 ADD LR5 LR5 LR6 ;;
 ADD LR5 LR5 LR6 ;;
 ADD LR5 LR5 LR6 ; SET LR0 CR0 ;;
 {% else %}
 SET LR3 LR13 ; SET LR2 CR0 ; SET LR6 CR0 ;;
tile_channel:
 SET LR1 LR14 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 ADDB LRD0 LR4 ;;
 SET LR0 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR6 1 ; INC LR5 {{ rows // 128 }}{% if rows % 128 %} ; INC LR4 {{ rows % 128 }}{% endif %} ;;
 {% if rows % 128 %}
 BLT.S LR4 LR10 tile_no_carry ;;
 SUB LR4 LR4 LR10 ; INC LR5 1 ;;
tile_no_carry:
 {% endif %}
 ADDBI LRD2 1 ;;
 SET LR0 CR0 ;; INC LR0 32 ;; BLT.S LR6 LR0 tile_channel ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR9 ; SET LR0 CR0 ;;
 {% endif %}
 {% if not phased %}INC LR9 1 ;{% endif %} INC LR0 {{ channels // 32 }} ;; BLT.S LR9 LR0 tile_group ;;

 {% if phased %}
 {# Two parity selections undo the interleave. The first groups four
    microtiles by channel stream; the second groups four streams by row.
    The gather scatters (row, stream, channel-in-stream) to lane
    64*(row//2) + 2*(row%2) + 32*(stream//2) + stream%2 + 4*channel. #}
 SET LR13 LR3 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 SET LR9 CR0 ; SET LR4 CR0 ; SET LR0 CR0 ;;
 INC LR9 {{ channels // 32 - 1 }} ; DEC LR4 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 SET LR1 LR9 ;; INC LR1 {{ channels // 32 }} ;;
 tile_streams:
 {% macro parity_copy(width, parity, dest, last_step, extra='') %}
 {% for part in range(4) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.STRIDE {{ width }} {{ 'on_inv' if parity % 2 else 'on' }} {{ 'on_inv' if parity // 2 else 'on' }} LR4 ; INC LR4 1{% if part != 3 %} ; INC LR5 1{% if part == 2 %} ; INC {{ dest }} 1{% endif %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% else %} ; {{ last_step }} ; LD.MULT R0 LR5 {{ cr.tmp }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp if width == 32 else cr.out0 }} {{ dest }}{{ extra }}{% endif %} ;;
 {% endfor %}
 {% endmacro %}
 {% for stream in range(4) %}
 {{ parity_copy(32, stream, 'LR9', 'SET LR5 LR6' if stream != 3 else 'INC LR5 1', ' ; INC LR6 4 ; BLT.S LR9 LR1 tile_streams' if stream == 3 else '') }}
 {% endfor %}
 {% for row in range(4) %}
 SET LR5 CR0 ;; INC LR5 {{ channels // 32 }} ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
 tile_phased_row_{{ row }}:
 {{ parity_copy(16, row, 'LR11', 'INC LR5 1', ' ; BLT.S LR5 LR1 tile_phased_row_' ~ row) }}
 {% endfor %}
 INC LR10 128 ;;
 {% else %}
 {# Stitch four 32-channel slices into each 128-lane row. #}
 SET LR4 CR0 ; SET LR9 CR0 ;;
 tile_unpack_row:
 SET LR5 CR0 ; SET LR6 CR0 ;;
 INC LR6 {{ channels // 128 - 1 }} ;;
 tile_unpack_chunk:
 SET LR2 LR14 ; SET LR3 LR15 ;;
 {% for group in range(4) %}
 SET LR0 LR14 ; SET LR1 LR15{% if loop.first %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
 ADDB LRD0 LR4 ;;
 {% for part in range(4) %}
 MULT.VE LR9 CR1 0 LR9 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0{% if part or group %} ; ADDBI LRD2 {{ 2 if phased else 8 }}{% endif %}{% if part %} ; ADDBI LRD0 8{% endif %}{% if part == 3 %} ; INC LR5 1{% if group < 3 %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR11 ; DEC LR6 1 ;;
 INC LR11 1 ; BGE.S LR6 CR0 tile_unpack_chunk ;;
 INC LR4 32 ;; BLT.S LR4 LR10 tile_unpack_row ;;
 {% endif %}
 INC LR8 4 ;; BLT.S LR8 LR10 tile_next ;;
 SET LR8 CR0 ; INC LR7 1 ;;
tile_next:
 {% if phased %}
 SET LR6 CR0 ;;
 {% for offset in range(0, rows // 4, 255) %}
 INC LR6 {{ [255, rows // 4 - offset] | min }} ;;
 {% endfor %}
 {% endif %}
 BLT.S LR11 LR12 tile_gather ;;
 {% if phased %}INC LR12 1 ;;{% endif %}
 {% else %}
 {# Gather the transposed view from the packed input into output rows. #}
 SET LR9 CR0 ;;
 {% for b in range(out0_d0) %}
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
 {% if b %}INC LR7 {{ b }} ;;{% endif %}
 {% for _ in range(out0_d1 // 255) %}INC LR11 255 ;;{% endfor %}
 {% if out0_d1 % 255 %}INC LR11 {{ out0_d1 % 255 }} ;;{% endif %}
 gather_row_{{ b }}:
 SET LR4 LR8 ;;
 {% for chunk in range((channels + 127) // 128) %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
  {% if out0_d0 == 4 and rows == 64 %}
 INC LR10 {{ ([128, channels - chunk * 128] | min) // 2 }} ;;
 gather_{{ b }}_{{ chunk }}:
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ;;
 ADDBI LRD2 1 ;;
 INC LR7 64 ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ;;
 ADDBI LRD2 1 ; DEC LR7 64 ; INC LR4 1 ;;
 DEC LR10 1 ;;
 BNE LR10 CR0 gather_{{ b }}_{{ chunk }} ;;
 {% elif out0_d0 == 4 and rows % 128 == 0 %}
 INC LR10 {{ ([128, channels - chunk * 128] | min) - 2 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 gather_{{ b }}_{{ chunk }}:
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 ADDBI LRD2 1 ; DEC LR10 1 ; BNE LR10 CR0 gather_{{ b }}_{{ chunk }} ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ;;
 {% else %}
 {# Walk the affine view with a lane carry, including the last partial chunk. #}
 SET LR6 LR7 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 SET LR13 CR0 ;;
 INC LR13 128 ; INC LR10 {{ [128, channels - chunk * 128] | min }} ;;
 gather_generic_{{ b }}_{{ chunk }}:
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 MULT.EE LR6 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7{% if rows // 128 %} ; INC LR4 {{ rows // 128 }}{% endif %}{% if rows % 128 %} ; INC LR6 {{ rows % 128 }}{% endif %} ;;
 {% if rows % 128 %}
 BLT.S LR6 LR13 gather_generic_next_{{ b }}_{{ chunk }} ;;
 SUB LR6 LR6 LR13 ; INC LR4 1 ;;
 gather_generic_next_{{ b }}_{{ chunk }}:
 {% endif %}
 ADDBI LRD2 1 ; DEC LR10 1 ;; BNE LR10 CR0 gather_generic_{{ b }}_{{ chunk }} ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ tail if chunk == (channels + 127) // 128 - 1 and channels % 128 else full }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 1 ;;
 {% endfor %}
  INC LR7 {{ out0_d0 }} ; DEC LR11 1 ;;
  SET LR10 CR0 ;; INC LR10 128 ;;
  BLT.S LR7 LR10 gather_next_{{ b }} ;;
  DEC LR7 128 ; INC LR8 1 ;;
 gather_next_{{ b }}:
 BNE LR11 CR0 gather_row_{{ b }} ;;
 {% endfor %}
 {% endif %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 CR0 ;; INC LR13 {{ (channels + 127) // 128 - 1 }} ;;
 SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
 {% if channels == 384 and in0_d0 == 1 %}
row_loop:
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ; SET LR9 LR15 ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.epsilon }} LR4 ; SET LR7 LR15 ;;
 {% for chunk in range(3) %}
 {{ scalar(first=true,fmt=iq) }} ; INC LR7 {{ 1 if loop.first else 2 }}{% if loop.first %} ; LD.MULT R1 LR0 {{ cr.tmp }}{% endif %} ;;
 MULT.RC.VE LR4 LR3 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}
 {% for chunk in range(3) %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0 ; LD.MULT R0 LR0 {{ cr.epsilon }}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE rsqrt {{ tail }} {{ q }} {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR5 LR2 ; SET LR9 LR15 ; SET LR10 LR11 ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR14 ; LD.MULT R0 LR11 {{ cr.gamma }} ;;
 LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR4 ;;
 {% macro fast_output(chunk) %}
 {% for i in range(2) %}
 {{ mac('LR4',loop.first) }}{% if loop.first %} ; INC LR10 {{ 3 if chunk == 0 else 1 }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {% for i in range(2) %}{% for reg in (['R1'] if i == 1 else ['R1','R0']) %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}{% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% elif loop.last and i == 1 %} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}{% endfor %}
 {% for i in range(2) %}
 {{ scalar() }}{% if not loop.last %} ; INC LR10 3 ; LD.MULT R0 LR10 {{ cr.beta }}{% if chunk %} ; INC LR5 1{% if chunk == 2 %} ; ADD LR2 LR6 CR1{% endif %}{% endif %}{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if chunk < 2 %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.gamma }}{% else %} ; BLT.S LR2 LR12 row_loop{% endif %}{% endif %} ;;
 {% endfor %}
 {% endmacro %}
 {% for chunk in range(3) %}{{ fast_output(chunk) }}{% endfor %}
 HALT ;;
 {% else %}
 row_loop:
  ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.out0 }}{% if compact and not scaled %} ; {{ scalar(first=true,imm='CR0',fmt=iq) }}{% endif %} ;;
 {% if not compact %}{{ scalar(first=true,imm='CR0',fmt=iq) }} ;;{% endif %}
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 {{ sum_scale }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if channels == 384 %}
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ; SET LR9 LR15 ; SET LR7 LR15 ;;
 {% elif compact %}
 {% for c in range(channels // 128 - 2) %}
 MULT.VE LR0 {{ sum_scale }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 {% endfor %}
 {% else %}
 sum_loop:
   MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
  BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 MULT.VE LR0 {{ sum_scale }} 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {% if scaled %}
 {# Split the exact scaled sum before broadcasting, so rounding its
    first piece does not discard the mean's residual. #}
 ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ; SET LR9 LR15 ; SET LR7 LR15 ; SET LR1 CR1 ;;
  LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR5 LR2 ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR1 ;;
 MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
   MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; DEC LR7 1 ; SET LR11 CR0 ;;
  LD.MULT R0 LR5 {{ cr.out0 }} ;;
  {% else %}{{ average(false) }}
 {% if channels == 384 %}
 {# Two mean pieces suffice for the 384-channel path. #}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; DEC LR7 1 ; SET LR5 LR2 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
  LD.MULT R0 LR5 {{ cr.out0 }} ;;
 {% else %}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1{% if compact %} ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %} ;;
 {% endif %}
 {% endif %}
 {% endif %}
 {% if channels == 384 or scaled %}{% for chunk in range(channels // 128) %}
   {% set first_scaled_chunk = loop.first and scaled %}
   {{ scalar(first=true,fmt=iq) }} ; INC LR7 2{% if first_scaled_chunk %} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ; INC LR11 255{% elif loop.first and not scaled %} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 {% for slot in slots[:2] %}
   MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% elif first_scaled_chunk %} ; INC LR11 57{% endif %} ;;
 {% endfor %}
  LD.MULT R0 LR9 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
  {% macro center_body(last=false) %}
   {% if not compact %}LD.MULT R0 LR5 {{ cr.out0 }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }}{% if compact %} ; INC LR7 2{% endif %} ;;
 {% for slot in slots %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last and channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 center_full ;;
 {{ encode('LR9',2,tail) }}
 B variance_start ;;
 center_full:
 {{ encode('LR9',2) }}
  INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1{% if compact and not last %} ; LD.MULT R0 LR5 {{ cr.out0 }}{% elif not compact %} ; BLT.S LR5 LR6 center_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
 {% if compact %}
 {% for chunk in range(channels // 128) %}{{ center_body(loop.last) }}{% endfor %}
 {% else %}
 center_loop:
 {{ center_body() }}
 {% endif %}
 {% endif %}
 variance_start:
 {# Signed E3 QF = 0x138. Its smaller steps near zero need the residual
    terms of the variance and a refined reciprocal square root. #}
 {% if scaled %}BEQ LR11 {{ cr.qf_out0 }}.L precise_variance ;;{% endif %}
 {% if channels != 384 and not scaled %}SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;{% endif %}
 {% if channels == 384 or scaled %}{% for chunk in range(channels // 128) %}
 {# The residual is retained for output; only the leading piece is squared. #}
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0{% if scaled %} ; B variance_ready{% endif %}{% endif %} ;;
 {% endfor %}{% else %}
 variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 {% if compact %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 2 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
  MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% endfor %}
 {% endif %}
 {% endif %}
 {% if scaled %}
  precise_variance:
 {% for chunk in range(channels // 128) %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for term in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;{% endfor %}
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR1{% endif %} ;;
 {% endfor %}
 variance_ready:
 {% endif %}
  {% if scaled %}
  {# For 512 channels, scale both pieces of the reduction by the exact
     reciprocal while broadcasting them. No reciprocal vector is needed. #}
  ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ;;
  LD.MULT R0 LR0 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  MULT.EE LR0 {{ sum_scale }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  MULT.EE LR0 {{ sum_scale }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
  {% else %}
   {{ average() }}
  LD.MULT R0 LR0 {{ cr.epsilon }} ;;
  {% endif %}
  {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1{% if channels == 384 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% if scaled %} ; SET LR10 CR0{% endif %} ;;
  {% if channels == 384 %}
   {# AAQ already rounded the seed to q; re-encoding it gives a zero residual. #}
     SET LR5 LR2 ; SET LR9 LR15 ; SET LR10 LR11 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
    {% elif compact %}
     {% if scaled %}BEQ LR11 CR1 refine_seed ;;{% endif %}
     SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {% endif %}
    {% if scaled %}B output_fast ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
    refine_seed:
    {% endif %}
    {% if scaled or not compact and channels != 384 %}
 {# Store variance and its residual while keeping the rsqrt seed resident. #}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR1 CR1 ;;
 LD.MULT R0 LR1 {{ cr.epsilon }} ;;
 {{ scalar(first=true) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ;;
 {{ mac('LR4') | replace('ACC.ADD','ACC.SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR3') | replace('ACC.ADD','ACC.SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ mac('LR0',true) }} ;;
 {# Halve the relative correction, then add the seed. #}
 {{ encode('LR1',1) }}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {% if scaled %}SET LR7 CR1 ;; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.epsilon }} LR3 ;;
  {{ mac('LR3',true) }} ;;
  {% else %}{{ scalar(first=true,imm=cr.half) }} ;;{% endif %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
  {{ encode('LR1',2) }}
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;
    {{ load_parts(0,2) }}
    {% if scaled %}B output_precise ;;{% endif %}
   {% endif %}
   {% macro output_body(chunk=0,precise=false) %}
 {% if scaled and not precise %}
 {# Keep both factor pieces in Ra; stage the centered chunks in LR8. #}
 {{ mac('LR0',true) }} ; INC LR10 {{ channels // 128 }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; SET LR1 LR14 ;;
 {{ mac('LR0') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 {{ mac('LR8',true) }} ; LD.MULT R1 LR1 {{ cr.tmp }} ; INC LR9 1 ;;
 MULT.RC.VV LR8 R1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 {{ mac('LR8') }} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {{ scalar() }} ; INC LR10 {{ channels // 128 }} ; LD.MULT R0 LR10 {{ cr.beta }}{% if chunk %} ; INC LR5 1{% if chunk == channels // 128 - 1 %} ; ADD LR2 LR6 CR1{% endif %}{% endif %} ;;
 {{ scalar() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if chunk < channels // 128 - 1 %} ; INC LR11 1 ; ADD LR10 LR11 CR1 ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; BLT.S LR2 LR12 row_loop{% endif %} ;;
 {% else %}
  {% if channels != 384 %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% endif %}
  {% for i in range(2) %}
   {% if channels == 384 %}
   {{ mac('LR4',loop.first) }}
  {% if loop.first %} ; INC LR10 {{ (channels + 127) // 128 if chunk == 0 else 1 }} ; LD.MULT R0 LR10 {{ cr.gamma }}
   {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
     {% elif compact and not precise %}
      {{ mac('LR0',loop.first) }}{% if loop.first %} ; INC LR10 {{ (channels + 127) // 128 }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% else %}
   {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% else %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
   {% if not loop.last %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; INC LR10 {{ (channels + 127) // 128 }} ;;{% endif %}
   {% if loop.last %}{{ mac('LR3') }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;{% endif %}
   {% endif %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
   {% for i in range(2) %}
  {% for reg in (['R1','R0'] if i == 0 or channels != 384 else ['R1']) %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% elif loop.last and i == 1 %} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
  {% for i in range(2) %}
  {{ scalar() }}{% if not loop.last %} ; INC LR10 {{ (channels + 127) // 128 }} ; LD.MULT R0 LR10 {{ cr.beta }}{% if (channels == 384 or scaled) and chunk %} ; INC LR5 1{% if chunk == (channels // 128 - 1) %} ; ADD LR2 LR6 CR1{% endif %}{% endif %}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if channels == 384 or scaled %}{% if chunk < channels // 128 - 1 %} ; INC LR11 1{% if channels == 384 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% elif scaled and not precise %} ; ADD LR10 LR11 CR1 ; LD.MULT R0 LR10 {{ cr.gamma }}{% endif %}{% else %} ; BLT.S LR2 LR12 row_loop{% endif %}{% endif %}{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% elif channels != 384 and not scaled %}
 INC LR5 1 ; INC LR11 1{% if channels != 384 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endif %}
 {% endmacro %}
 {% if channels == 384 or scaled %}
 {% if scaled %}output_fast:{% endif %}
 {% for chunk in range(channels // 128) %}{{ output_body(chunk) }}{% endfor %}
    {% else %}
 output_loop:
 {{ output_body() }}
 row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 {% endif %}
  HALT ;;
  {% if scaled %}
  output_precise:
   {% for chunk in range(channels // 128) %}{{ output_body(chunk,true) }}{% endfor %}
   HALT ;;
   {% endif %}
 {% endif %}
