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
 {# For two chunks with a short tail, use two mean pieces and square only
    the leading centered piece. Keep the centered residual for the affine
    output, where dropping it would lose the subtraction precision. #}
 {% set fast = channels > 128 and channels <= 240 %}
{% macro load_parts(n,count=3) %}
 {{ at('LR1',n) }}
 {% for slot in slots[:count] %}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ slot }}{% if not loop.first %} ; INC LR1 1{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro encode(reg,pieces,ds=full,advance=false) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }}{% if advance %} ; INC LR5 1{% if fast %} ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %}{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro save(n,pieces=2) %}
 {{ at('LR1',n) }}{{ encode('LR1',pieces) }}
{% endmacro %}
{% macro average(epsilon=false) %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 {% if channels != 384 %}MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if epsilon %} ; LD.MULT R0 LR0 {{ cr.epsilon }}{% endif %} ;;{% endif %}
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
 {% if (rows == 64 or rows % 128 == 0) and channels > 128 and rows <= 4096 %}
 {# Remove physical padding, then gather eight-channel scratch tiles
    with 16 adjacent logical rows per channel. Emit in [1, 0] order. #}
 {% set chunks = (channels + 127) // 128 %}
 {% set tile = 16 %}
 {% macro pack_tile_row(r,c) %}
 {% set width = [128,channels-128*c]|min %}
 LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR0 LR14 ; SET LR1 LR15 ;;
 {% for k in range(0,width,8) %}
 {% set dst = (r*channels+c*128+k)%128 %}
 MULT.VE LR5 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0{% if k %} ; ADDBI LRD0 8{% endif %}{% if dst %} ; ADDBI LRD2 8{% else %} ; SET LR2 LR14 ; SET LR3 LR15{% endif %}{% if loop.last %} ; INC LR4 1{% endif %}{% if dst == 112 %} ; INC LR13 1{% endif %}{% if dst == 120 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.flat }} LR13{% endif %} ;;
 {% endfor %}
 {% endmacro %}
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
 DEC LR13 1 ;;
 SET LR11 CR0 ;;
 {% for n in range(0,rows//8-1,255) %}INC LR11 {{[255,rows//8-1-n]|min}} ;;{% endfor %}
 pack_tiles:
 {% for r in range(8) %}{% for c in range(chunks) %}{{ pack_tile_row(r,c) }}{% endfor %}{% endfor %}
 DEC LR11 1 ; BNE LR11 CR0 pack_tiles ;;
 SET LR6 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
 DEC LR12 1 ;;
 tile_next_input:
 SET LR4 LR6 ; SET LR5 LR7 ; SET LR8 CR0 ;;
 SET LR11 CR0 ;;
 {{ at('LR13',channels//8-1) }}
 SET LR0 LR14 ; SET LR1 LR15 ;;
 ADDB LRD0 LR7 ; DEC LR8 1 ;;
 ADDBI LRD0 {{72 if rows == 64 else 8}} ;;
 tile_channels:
 SET LR2 LR9 ; SET LR3 LR10 ; INC LR8 1 ; LD.MULT R0 LR4 {{ cr.flat }} ;;
 {% for c in range(8) %}
 MULT.VE LR11 CR1 0 LR11 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD0 {{(-72 if c%2 == 0 else 56) if rows == 64 else -8}}{% if c %} ; ADDBI LRD2 -63{% endif %} ;;
 MULT.VE LR11 CR1 0 LR11 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD0 8 ; ADDBI LRD2 64{% if rows != 64 or c%2 %} ; INC LR4 {{[1, rows//128]|max}}{% if c != 7 %} ; LD.MULT R0 LR4 {{ cr.flat }}{% endif %}{% endif %}{% if c == 7 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR8 ; BLT.S LR8 LR13 tile_channels{% endif %} ;;
 {% endfor %}
 SET LR5 CR0 ; SET LR13 CR0 ;;
 INC LR13 120 ;;
 tile_emit:
 SET LR4 CR0 ; SET LR0 LR14 ; SET LR1 LR15 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for chunk in range(chunks) %}
 {% for group in range(([128,channels-128*chunk]|min)//8) %}
 {% if loop.first and not chunk %}ADDB LRD0 LR5 ; SET LR2 LR14 ; SET LR3 LR15 ;;
 {% endif %}
 MULT.VE LR11 CR1 0 LR11 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0{% if loop.first and chunk %} ; SET LR2 LR14 ; SET LR3 LR15{% elif not loop.first %} ; ADDBI LRD2 8{% endif %}{% if loop.index == 2 %} ; INC LR12 1{% endif %}{% if not loop.last or chunk != chunks-1 %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ tail if chunk == chunks-1 and channels%128 else full }} {{ iq }} {{ cr.out0 }} LR12{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR5 8 ; BLT.S LR5 LR13 tile_emit ;;
 INC LR7 {{tile}} ; INC LR11 {{64 if rows == 64 else 128}} ;;
 BLT.S LR7 LR11 tile_base_ready ;;
 SUB LR7 LR7 LR11 ; INC LR6 1 ;;
 tile_base_ready:
 SET LR13 CR0 ;;
 {% for n in range(0,rows*chunks-1,255) %}INC LR13 {{ [255, rows*chunks-1-n]|min }} ;;{% endfor %}
 BLT.S LR12 LR13 tile_next_input ;;
 INC LR12 1 ;;
 {% elif false %}
 {# Remove the physical row padding in eight-lane slices. Eight physical
    feature rows make an integral number of packed rows for every C. #}
 {% set chunks = (channels + 127) // 128 %}
 {% set src = cr.flat if chunks == 2 else cr.in0 %}
 {% macro pack_row(r,c) %}
 {% set width = [128,channels-128*c]|min %}
 LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR0 LR14 ; SET LR1 LR15 ;;
 {% for k in range(0,width,8) %}
 {% set dst = (r*channels+c*128+k)%128 %}
 MULT.VE LR5 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0{% if k %} ; ADDBI LRD0 8{% endif %}{% if dst %} ; ADDBI LRD2 8{% else %} ; SET LR2 LR14 ; SET LR3 LR15{% endif %}{% if loop.last and dst %} ; INC LR4 1{% endif %} ;;
 {% if dst == 120 %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.flat }} LR9 ;;
 INC LR9 1 ;;
 {% endif %}
 {% endfor %}
 {% endmacro %}
 {% if chunks == 2 %}
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
 {{ at('LR11',0) }}
 {% for n in range(0,rows//8,255) %}INC LR11 {{ [255,rows//8-n]|min }} ;;{% endfor %}
 pack_group:
 {% for r in range(8) %}
 {% for c in range(chunks) %}{{ pack_row(r,c) }}{% endfor %}
 {% endfor %}
 DEC LR11 1 ; BNE LR11 CR1 pack_group ;;
 {% endif %}

 {# With no padding, the affine view advances by whole rows (or by
    half a row for a 64-row view). Keep each loop at a fixed phase. #}
 {% macro gather_chunk(chunk) %}
 {% set count = [128, channels-128*chunk]|min %}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
 INC LR10 {{ count//(2 if rows == 64 else 1)-2 }} ; LD.MULT R0 LR4 {{ src }} ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7{% if rows != 64 %} ; INC LR4 {{ rows//128 }} ; LD.MULT R0 LR4 {{ src }}{% endif %} ;;
 {% if rows == 64 %}
 MULT.EE LR8 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ src }} ;;
 {% endif %}
 gather_lanes_{{ chunk }}:
 {% if rows == 64 %}
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ;;
 MULT.EE LR8 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ src }} ; DEC LR10 1 ; BNE LR10 CR1 gather_lanes_{{ chunk }} ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ;;
 MULT.EE LR8 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR4 1 ;;
 {% else %}
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR4 {{ rows//128 }} ; LD.MULT R0 LR4 {{ src }} ; DEC LR10 1 ; BNE LR10 CR1 gather_lanes_{{ chunk }} ;;
 MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; INC LR4 {{ rows//128 }} ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ tail if count < 128 else full }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 {{ 7 if chunk == chunks - 1 else 1 }} ;;
 {% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
 SET LR6 CR0 ; SET LR12 CR0 ; SET LR9 CR0 ;;
 {% set groups = 1 if rows == 64 else rows//128 %}
 INC LR12 {{ groups }} ; SET LR15 CR0 ;;
 INC LR15 3 ;;
 gather_batch:
 SET LR13 CR0 ; SET LR14 LR12 ; ADD LR9 LR6 LR6 ;;
 gather_block:
 SET LR7 LR6 ; SET LR11 CR0 ;;
 INC LR11 {{ 16 if rows == 64 else 32 }} ;;
 {% if rows == 64 %}SET LR8 LR7 ;; INC LR8 64 ;;{% endif %}
 gather_row:
 SET LR4 LR13 ;;
 {% for chunk in range(chunks) %}{{ gather_chunk(chunk) }}{% endfor %}
 INC LR7 4 ; DEC LR11 1{% if rows == 64 %} ; INC LR8 4{% endif %} ; BNE LR11 CR1 gather_row ;;
 INC LR13 1 ; DEC LR14 1 ; BNE LR14 CR1 gather_block ;;
 INC LR6 1 ; BLT.S LR6 LR15 gather_batch ;;
 SET LR12 CR0 ;;
 {% for n in range(0, rows * chunks, 255) %}INC LR12 {{ [255, rows * chunks - n]|min }} ;;{% endfor %}
 {% else %}
 {# Gather the strided logical view from the padded physical rows. #}
 SET LR9 CR0 ; SET LR13 CR0 ;;
 {% for n in range(channels // 255) %}INC LR13 255 ;;{% endfor %}
 {% if channels % 255 %}INC LR13 {{ channels % 255 }} ;;{% endif %}
 {% for b in range(out0_d0) %}
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
 {{ at('LR9',b*((channels+127)//128)) }}
 {% if b %}INC LR8 {{ b }} ;;{% endif %}
 {% for n in range(out0_d1 // 255) %}INC LR11 255 ;;{% endfor %}
 {% if out0_d1 % 255 %}INC LR11 {{ out0_d1 % 255 }} ;;{% endif %}
 gather_new_row_{{ b }}:
 SET LR4 LR7 ; SET LR6 LR8 ;;
 {% for chunk in range((channels + 127) // 128) %}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR10 CR0 ;;
 INC LR10 {{ [128, channels - chunk * 128] | min }} ;;
 gather_new_{{ b }}_{{ chunk }}:
 SET LR12 LR6 ; SET LR1 LR4 ; SET LR0 CR0 ;;
 {% for k in range((channels + 127) // 128 - 1) %}ADD LR1 LR1 LR4 ; INC LR0 128 ;;{% endfor %}
 {% if channels <= 128 %}INC LR0 128 ;;{% endif %}
 BLT.S LR12 LR0 gather_low_{{ b }}_{{ chunk }} ;;
 DEC LR12 128 ; INC LR1 1 ;;
 gather_low_{{ b }}_{{ chunk }}:
 LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR0 CR0 ; SET LR1 CR0 ;;
 MULT.EE LR12 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; DEC LR10 1 ;;
 ADDBI LRD2 1{% if rows // channels < 255 and rows // channels %} ; INC LR4 {{ rows // channels }}{% endif %}{% if rows % channels < 255 and rows % channels %} ; INC LR6 {{ rows % channels }}{% endif %} ;;
 {% for n in range((rows // channels) // 255) %}INC LR4 255 ;;{% endfor %}
 {% if rows // channels >= 255 and (rows // channels) % 255 %}INC LR4 {{ (rows // channels) % 255 }} ;;{% endif %}
 {% for n in range((rows % channels) // 255) %}INC LR6 255 ;;{% endfor %}
 {% if rows % channels >= 255 and (rows % channels) % 255 %}INC LR6 {{ (rows % channels) % 255 }} ;;{% endif %}
 BLT.S LR6 LR13 gather_carry_done_{{ b }}_{{ chunk }} ;;
 SUB LR6 LR6 LR13 ; INC LR4 1 ;;
 gather_carry_done_{{ b }}_{{ chunk }}:
 BNE LR10 CR0 gather_new_{{ b }}_{{ chunk }} ;;
 ACTIVATE.QUANTIZE identity {{ tail if chunk == (channels + 127) // 128 - 1 and channels % 128 else full }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 1 ;;
 {% endfor %}
 INC LR8 {{ out0_d0 }} ; DEC LR11 1 ; INC LR9 {{ (out0_d0-1)*((channels+127)//128) }} ;;
 BLT.S LR8 LR13 gather_base_done_{{ b }} ;;
 SUB LR8 LR8 LR13 ; INC LR7 1 ;;
 gather_base_done_{{ b }}:
 BNE LR11 CR0 gather_new_row_{{ b }} ;;
 {% endfor %}
 SET LR12 CR0 ;;
 {% for n in range(0,rows*((channels+127)//128),255) %}INC LR12 {{ [255,rows*((channels+127)//128)-n]|min }} ;;{% endfor %}
 {% endif %}
 {% if false %}
 {% if in0_d0 == 1 and out0_d0 == 1 and rows % 4 == 0 and channels % 128 == 0 %}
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
 SET LR10 CR0 ; SET LR1 LR14 ;;
 ADDB LRD0 LR8 ; DEC LR4 {{ 128 - rows % 128 }} ;;
 {% endif %}
tile_group:
 {% if phased %}
 SET LR3 LR13 ; SET LR0 LR5 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% for trip in range(8) %}
  {% for i in range(4) %}
  MULT.VE LR10 CR1 0 LR10 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4{% if i %} ; ADDBI LRD2 1{% endif %}{% if not loop.last %} ; LD.MULT R0 LR0 {{ cr.in0 }} ; ADD LR0 {% if i == 0 %}LR5{% else %}LR0{% endif %} LR6{% if i == 2 %} ; INC LR5 {{ rows // 128 }}{% endif %}{% else %} ; DEC LR4 {{ 128 - rows % 128 }} ; BLT.S LR4 CR0 tile_phase_no_carry_{{ trip }}{% endif %} ;;
  {% endfor %}
  ADDBI LRD2 1 ; ADDBI LRD0 {{ rows % 128 - 128 }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B tile_phase_done_{{ trip }} ;;
tile_phase_no_carry_{{ trip }}:
  ADDBI LRD2 1 ; ADDBI LRD0 {{ rows % 128 }} ; INC LR4 128 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
tile_phase_done_{{ trip }}:
 {% endfor %}
  ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR9 ; SET LR0 LR9 ;;
 INC.MODP2 LR0 CR1 2 ; INC LR9 1 ;;
 BNE LR0 CR0 tile_group ;;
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

 {# Each microtile contains four contiguous 32-channel slices. Stitch
    four slices into each 128-lane row without changing its lane order. #}
 SET LR4 CR0 ; SET LR9 CR0{% if phased %} ; INC LR10 128{% endif %} ;;
 {% if phased %}
 SET LR3 LR13 ;;
 ADDBI LRD2 1 ;;
 SET LR6 LR3 ;;
 {% endif %}
tile_unpack_row:
 {% if phased %}
 {% macro unpack_phased(first,last) %}
 {# Walk the destination continuously across all four slices. Reset the
    source byte indices in the first multiply of each subsequent slice. #}
 {# Only the upper four source bytes start one lane later. #}
 {% if first %}SET LR0 LR14 ; SET LR1 LR15 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;{% endif %}
 {% for group in range(4) %}
 {% for part in range(4) %}
 MULT.VE LR9 CR1 0 LR9 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 0{% if part or group %} ; ADDBI LRD2 2 ; ADDBI LRD0 {{ 8 if part else -24 }}{% else %} ; SET LR2 LR13 ; SET LR3 LR6 ; ADDB LRD0 LR4{% endif %}{% if part == 3 %} ; INC LR5 1{% if group < 3 or not last %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR11 ; INC LR11 1{% if not last %} ; SET LR0 LR14 ; SET LR1 LR15{% endif %} ;;
 {% endmacro %}
 SET LR5 CR0 ;;
 {% for chunk in range(channels // 128) %}{{ unpack_phased(loop.first,loop.last) }}{% endfor %}
 {% else %}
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
 {% endif %}
 INC LR4 32 ;; BLT.S LR4 LR10 tile_unpack_row ;;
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
row_loop:
 {% if channels > 128 and channels <= 240 %}
 SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM LR0 {{ tail }} ; ADD LR6 LR2 CR1 ;;
 {% else %}
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
 {{ scalar(first=true,imm='CR0',fmt=iq) }} ;;
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 {{ cr.half if channels == 384 else 'CR1' }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if channels == 384 %}
  MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ; SET LR9 LR15 ; SET LR7 LR15 ;;
 {% else %}
 sum_loop:
   MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
  BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 MULT.VE LR0 {{ cr.half if channels == 384 else 'CR1' }} 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {% endif %}
 {% if channels == 384 %}
 ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.epsilon }} LR4 ; SET LR7 LR15 ;;
 LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR5 LR2 ;;
 {% else %}
 {{ average() }}
 {{ save(27,2 if fast else 3) }}
 {{ reset_chunks() }}
 {{ load_parts(27,2 if fast else 3) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1{% if compact %} ; LD.MULT R0 LR5 {{ cr.out0 }}{% endif %} ;;
 {% endif %}
 {% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
  {% if loop.first %}LD.MULT R0 LR5 {{ cr.out0 }} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }} ; INC LR7 {{ 1 if loop.first else 2 }} ;;
  MULT.RC.VE LR4 LR3 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
  {% macro center_body(last=false, unrolled=false) %}
    {% if not compact and not (fast and last) %}LD.MULT R0 LR5 {{ cr.out0 }}{% if channels % 128 == 0 %} ; INC LR7 2{% elif unrolled and last %} ; INC LR9 1{% endif %} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }}{% if compact %} ; INC LR7 2{% elif fast and last %} ; INC LR9 1{% endif %} ;;
  {% for slot in (slots[:2] if fast else slots) %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last and channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
  {% if not unrolled %}BNE LR5 LR6 center_full ;;{% endif %}
  {% if not unrolled or last %}
  {{ encode('LR9',2,tail) }}
  {% if not unrolled %}B variance_start ;;{% endif %}
  {% endif %}
  {% if not unrolled or not last %}
  {% if not unrolled %}
  center_full:
  {% endif %}
   {{ encode('LR9',2,full,unrolled) }}
    {% if not unrolled %}INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;{% endif %}
  {% endif %}
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1{% if compact and not last %} ; LD.MULT R0 LR5 {{ cr.out0 }}{% elif not compact %} ; BLT.S LR5 LR6 center_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
  {% if channels % 128 and channels <= 256 %}
  {% for chunk in range((channels + 127) // 128) %}{{ center_body(loop.last,true) }}{% endfor %}
  {% elif compact %}
 {% for chunk in range(channels // 128) %}{{ center_body(loop.last) }}{% endfor %}
 {% else %}
 center_loop:
 {{ center_body() }}
 {% endif %}
 {% endif %}
 variance_start:
 {% if channels != 384 %}{% if not fast %}SET LR5 LR2 ; {% endif %}SET LR9 LR15{% if fast %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; {{ scalar(first=true,imm='CR0') }}{% endif %} ;;{% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
 {# The residual is retained for output; only the leading piece is squared. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0{% endif %} ;;
 {% endfor %}{% else %}
 {% macro variance_body(unrolled=false,first=false) %}
 {% if channels > 128 and channels <= 240 %}
  {% if fast %}
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }}{% if first %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
  {% else %}
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
  MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if first %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
  {% endif %}
 {% else %}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
     {% if compact or fast %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 2 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
   MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1{% if not unrolled %} ; BLT.S LR5 LR6 variance_loop{% endif %}{% endif %} ;;
 {% endfor %}
 {% endif %}
 {% endif %}
 {% endmacro %}
 {% if not compact and channels <= 256 %}
 {% for chunk in range((channels + 127) // 128) %}{{ variance_body(true,loop.first) }}{% endfor %}
 {% else %}
 variance_loop:
 {{ variance_body() }}
 {% endif %}
 {% endif %}
 {% if channels == 384 %}
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE rsqrt {{ tail }} {{ q }} {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR5 LR2 ; SET LR9 LR15 ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR14 ; LD.MULT R0 LR11 {{ cr.gamma }} ;;
 LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR4 ; SET LR10 LR11 ;;
 {% else %}
 {{ average(fast) }}
 {% if not fast %}LD.MULT R0 LR0 {{ cr.epsilon }} ;;{% endif %}
  {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1{% if channels == 384 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %} ;;
     {% if compact or fast %}
     {# These paths use the LUT seed directly for the affine multiply. #}
     SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {% else %}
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
 {{ scalar(first=true,imm=cr.half) }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR1 CR0 ;;
  {{ encode('LR1',2) }}
   SET LR5 LR2 ; SET LR9 LR15 ; SET LR11 CR0 ;;
   {{ load_parts(0,2) }}
    {% endif %}
    {% endif %}
 {% macro output_body(chunk=0,unrolled=false,last=false) %}
  {% if channels != 384 and not (fast and chunk) %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }}{% if unrolled and chunk and channels % 128 %} ; INC LR5 1{% endif %} ;;{% elif chunk and not fast %}SET LR10 LR11 ;;{% endif %}
  {% for i in range(2) %}
   {% if channels == 384 %}
   {{ mac('LR4',loop.first) }}
   {% if loop.first %} ; LD.MULT R0 LR10 {{ cr.gamma }} ; INC LR10 {{ (channels + 127) // 128 }}
   {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
    {% elif compact or fast %}
     {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% if fast and chunk %} ; INC LR5 1{% endif %} ; INC LR10 {{ 1 if fast and chunk else (channels + 127) // 128 }} ;; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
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
    {{ scalar() }}{% if not loop.last %} ; INC LR10 {{ (channels + 127) // 128 }} ; LD.MULT R0 LR10 {{ cr.beta }}{% if channels == 384 and chunk %} ; INC LR5 1{% if chunk == 2 %} ; ADD LR2 LR6 CR1{% endif %}{% endif %}{% elif unrolled and channels % 128 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if last %} ; ADD LR2 LR6 CR1{% else %} ; INC LR11 1{% if fast %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% endif %}{% elif channels % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if channels == 384 %}{% if chunk < 2 %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.gamma }}{% else %} ; BLT.S LR2 LR12 row_loop{% endif %}{% endif %}{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
  {% if not unrolled %}BNE LR5 LR6 output_full ;;{% endif %}
   {% if not unrolled %}
  {{ store(tail) }}
  {% if not unrolled %}B row_next ;;{% endif %}
  {% endif %}
  {% if not unrolled or not last %}
  {% if not unrolled %}
  output_full:
  {% endif %}
   {% if not unrolled %}{{ store(full) }}{% endif %}
   {% if not unrolled %}INC LR5 1 ; INC LR11 1 ; B output_loop ;;{% endif %}
  {% endif %}
 {% elif channels != 384 %}
 INC LR5 1 ; INC LR11 1{% if channels != 384 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
 {% if channels == 384 %}
 {% for chunk in range(3) %}{{ output_body(chunk) }}{% endfor %}
    {% elif channels % 128 and channels <= 256 %}
  {% for chunk in range((channels + 127) // 128) %}{{ output_body(chunk,true,loop.last) }}{% endfor %}
   BLT.S LR2 LR12 row_loop ;;
    {% else %}
 output_loop:
 {{ output_body() }}
 row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 {% endif %}
 HALT ;;
