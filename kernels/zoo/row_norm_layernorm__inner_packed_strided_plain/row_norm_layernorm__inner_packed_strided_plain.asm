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
 {% set compact = false %}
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
{% macro average() %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR1 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR3 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.crow }} LR4 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
 {% if channels != 384 %}MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;{% endif %}
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR5 ;;
 LD.MULT R0 LR5 {{ cr.work }} ; ADD LR1 LR5 LR12 ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR1 ;;
{% endmacro %}
{% if false %}
 {% if in0_d0 == 4 and rows == 1024 and channels == 144 %}
 {# Transpose eight view rows at a time through 8x8 microtiles. #}
 {% macro pattern(reg,start,step) %}
 SET {{ reg }} CR0 ;; INC {{ reg }} {{ start + 3 * step }} ;;
 {% for i in range(2,-1,-1) %}
 {% for bit in range(8) %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}
 {% if start + i * step %}INC {{ reg }} {{ start + i * step }} ;;{% endif %}
 {% endfor %}
 {% endmacro %}
 SET LR9 CR0 ; SET LR8 CR0 ; SET LR0 CR0 ;;
 {{ pattern('LR2',0,8) }}{{ pattern('LR3',32,8) }}
 SET LR11 CR0 ;; INC LR11 18 ;;
 {% for b in range(4) %}
 {{ pattern('LR6',b,4) }}{{ pattern('LR7',b+16,4) }}
 SET LR12 CR0 ;; INC LR12 32 ;;
 tile_batch_{{ b }}:
 SET LR1 LR8 ; SET LR10 CR0 ; SET LR0 CR0 ;;
 SET LR4 LR2 ; SET LR5 LR3 ;;
 tile_pack_{{ b }}:
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 {% for c in range(8) %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD6 LRD4 0 ; INC LR1 8{% if not loop.first %} ; ADDBI LRD4 1{% endif %}{% if not loop.last %} ; LD.MULT R0 LR1 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR10{% endif %} ;;
 {% endfor %}
 INC LR10 1 ; ADDBI LRD4 -7 ; BLT.S LR10 LR11 tile_pack_{{ b }} ;;
 SET LR4 LR14 ; SET LR5 LR15 ; SET LR13 CR0 ;; INC LR13 8 ;;
 tile_unpack_{{ b }}:
 SET LR10 CR0 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% for c in range(16) %}
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD14 LRD4 0{% if not loop.first %} ; ADDBI LRD4 8{% endif %} ; INC LR10 1{% if not loop.last %} ; LD.MULT R0 LR10 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.out0 }} LR9{% endif %} ;;
 {% endfor %}
 INC LR9 1 ; ADDBI LRD4 -120 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD14 LRD4 0 ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD14 LRD4 0 ; ADDBI LRD4 8 ; ACTIVATE.QUANTIZE identity {{ tail }} {{ iq }} {{ cr.out0 }} LR9 ;;
 INC LR9 1 ; DEC LR13 1 ; ADDBI LRD14 8 ;;
 ADDBI LRD4 -8 ; BLT.S CR0 LR13 tile_unpack_{{ b }} ;;
 ADDBI LRD14 -64 ;;
 ADDBI LRD6 32 ; DEC LR12 1 ;;
 SET LR0 LR12 ;; INC.MODP2 LR0 CR0 2 ;; BNE LR0 CR0 tile_nocarry_{{ b }} ;;
 ADDBI LRD6 -128 ; INC LR8 1 ;;
 tile_nocarry_{{ b }}:
 BNE LR12 CR0 tile_batch_{{ b }} ;;
 SET LR8 CR0 ;;
 {% endfor %}
 SET LR12 CR0 ;;
 {% for i in range(8) %}INC LR12 255 ;;{% endfor %}
 INC LR12 8 ;;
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
   SET LR6 LR7 ; INC LR10 {{ ([128, channels - chunk * 128] | min) // 2 - 1 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
   INC LR6 64 ;;
  gather_{{ b }}_{{ chunk }}:
   MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 1 ;;
   MULT.EE LR6 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
   ADDBI LRD2 1 ; DEC LR10 1 ; BNE LR10 CR0 gather_{{ b }}_{{ chunk }} ;;
  {% elif out0_d0 == 4 and rows % 128 == 0 %}
   {% if channels == 144 and chunk == 1 %}
   LD.MULT R0 LR4 {{ cr.in0 }} ;;
   {% for i in range(16) %}
   MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7{% if not loop.first %} ; ADDBI LRD2 1{% endif %}{% if not loop.last %} ; INC LR4 {{ rows // 128 }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
   {% endfor %}
   {% else %}
   INC LR10 {{ ([128, channels - chunk * 128] | min) - 3 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
  MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 gather_{{ b }}_{{ chunk }}:
  MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADDBI LRD2 1 ; DEC LR10 1 ; BNE LR10 CR0 gather_{{ b }}_{{ chunk }} ;;
   MULT.EE LR7 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR4 {{ rows // 128 }} ; ADDBI LRD2 1 ;;
   {% endif %}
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
{% macro imm(reg,n) %}
 SET {{ reg }} CR0 ;;
 {% for _ in range(n // 255) %}INC {{ reg }} 255 ;;{% endfor %}
 {% if n % 255 %}INC {{ reg }} {{ n % 255 }} ;;{% endif %}
{% endmacro %}
{% set k = (channels + 127) // 128 %}
// Gather the affine view in token-major order (batch is the minor index).
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 {{ imm('LR13',128) }}
gather_row:
 SET LR4 LR8 ; SET LR6 LR7 ;;
 {% for chunk in range(k) %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
 INC LR10 {{ [128, channels - chunk * 128] | min }} ;;
gather_chunk_{{ chunk }}:
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 MULT.EE LR6 CR1 0 LR5 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; DEC LR10 1{% if rows // 128 %} ; INC LR4 {{ rows // 128 }}{% endif %} ;;
 {% if rows % 128 %}
 INC LR6 {{ rows % 128 }} ;;
 BLT.S LR6 LR13 gather_carry_{{ chunk }} ;;
 SUB LR6 LR6 LR13 ; INC LR4 1 ;;
gather_carry_{{ chunk }}:
 {% endif %}
 ADDBI LRD2 1 ; BNE LR10 CR0 gather_chunk_{{ chunk }} ;;
 ACTIVATE.QUANTIZE identity {{ tail if loop.last and channels % 128 else full }} {{ iq }} {{ cr.work }} LR9 ;;
 INC LR9 1 ;;
 {% endfor %}
 INC.MODP2 LR7 CR1 7 ;;
 BNE LR7 CR0 gather_next ;;
 INC LR8 1 ;;
gather_next:
 BLT.S LR9 LR12 gather_row ;;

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
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.work }} ;;
 {{ scalar(first=true,imm='CR0',fmt=iq) }} ;;
  {% if channels % 128 and channels != 144 %}
  BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 {{ cr.half if channels == 384 else 'CR1' }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.work }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
 {% if channels == 384 %}
   MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.work }} ; SET LR9 LR15 ; SET LR7 LR15 ;;
 {% else %}
 sum_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.work }} ;;
  BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
  MULT.VE LR0 {{ cr.half if channels == 384 else 'CR1' }} 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 and channels != 144 %} ; B sum_done{% endif %} ;;
 {% endif %}
  {% if channels % 128 and channels != 144 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {% if channels == 384 %}
  SET LR1 CR0 ;; INC LR1 4 ;;
  ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR4 ; SET LR7 LR15 ;;
 LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR5 LR2 ;;
 {% else %}
 {{ average() }}
 {{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
  DEC LR7 1{% if compact %} ; LD.MULT R0 LR5 {{ cr.work }}{% endif %} ;;
 {% endif %}
 {% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
   {% if loop.first %}LD.MULT R0 LR5 {{ cr.work }} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }} ; INC LR7 {{ 1 if loop.first else 2 }} ;;
  MULT.RC.VE LR4 LR3 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.work }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}{% else %}
  {% macro center_body(last=false, fixed=false) %}
   {% if not compact %}LD.MULT R0 LR5 {{ cr.work }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;{% endif %}
  {{ scalar(first=true,fmt=iq) }}{% if compact %} ; INC LR7 2{% endif %} ;;
 {% for slot in slots %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last and channels % 128 == 0 %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
  {% if fixed %}
  {{ encode('LR9',2,tail if last else full) }}
  {% if not last %}INC LR9 1 ; INC LR5 1 ;;{% endif %}
  {% else %}
  BNE LR5 LR6 center_full ;;
 {{ encode('LR9',2,tail) }}
 B variance_start ;;
 center_full:
 {{ encode('LR9',2) }}
  INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
  {% endif %}
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
   {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1{% if compact and not last %} ; LD.MULT R0 LR5 {{ cr.work }}{% elif not compact %} ; BLT.S LR5 LR6 center_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
  {% if channels == 144 %}
  {% for chunk in range(2) %}{{ center_body(loop.last, true) }}{% endfor %}
  {% elif compact %}
 {% for chunk in range(channels // 128) %}{{ center_body(loop.last) }}{% endfor %}
 {% else %}
 center_loop:
 {{ center_body() }}
 {% endif %}
 {% endif %}
 variance_start:
 {% if channels != 384 %}SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;{% endif %}
 {% if channels == 384 %}{% for chunk in range(3) %}
 {# The residual is retained for output; only the leading piece is squared. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0{% endif %} ;;
 {% endfor %}{% else %}
   {% macro variance_body() %}
  LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
  {% if compact or channels == 144 %}
  MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 2 ; INC LR5 1{% if compact %} ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% else %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
   MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1{% if channels != 144 %} ; BLT.S LR5 LR6 variance_loop{% endif %}{% endif %} ;;
 {% endfor %}
  {% endif %}
  {% endmacro %}
  {% if channels == 144 %}
  {% for chunk in range(2) %}{{ variance_body() }}{% endfor %}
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
 {{ average() }}
  SET LR1 CR0 ;; INC LR1 3 ; LD.MULT R0 LR1 {{ cr.crow }} ;;
  {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1{% if channels == 384 %} ; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %} ;;
    {% if compact %}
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
  SET LR10 CR0 ;; INC LR10 4 ; LD.MULT R0 LR10 {{ cr.crow }} ;;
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
 {% macro output_body(chunk=0) %}
 {% if channels != 384 %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif chunk %}SET LR10 LR11 ;;{% endif %}
  {% for i in range(2) %}
   {% if channels == 384 %}
   {{ mac('LR4',loop.first) }}
   {% if loop.first %} ; LD.MULT R0 LR10 {{ cr.gamma }} ; INC LR10 {{ (channels + 127) // 128 }}
   {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
    {% elif compact %}
     {{ mac('LR0',loop.first) }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; INC LR10 {{ (channels + 127) // 128 }} ;; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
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
  {% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% elif loop.last and i == 1 %} ; INC LR9 1 ; SET LR10 LR11{% endif %} ;;
 {% endfor %}
 {% endfor %}
   INC LR10 {{ 2*k }} ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
   {{ scalar() }} ; INC LR10 {{ k }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% if channels == 384 and chunk %} ; INC LR5 1{% if chunk == 2 %} ; ADD LR2 LR6 CR1{% endif %}{% endif %} ;;
   {{ scalar() }} ;;
   {% if channels % 128 == 0 %}
   {{ store(full) }}
   {% if channels == 384 %}{% if chunk < 2 %}INC LR11 1 ; LD.MULT R0 LR11 {{ cr.gamma }} ;;{% else %}BLT.S LR2 LR12 row_loop ;;{% endif %}{% endif %}
   {% endif %}
  {% if channels == 192 or channels == 144 %}
   {{ store(tail if chunk == 1 else full) }}
   {% if chunk == 1 %}ADD LR2 LR6 CR1 ;;{% endif %}
  {% if chunk == 0 %}INC LR5 1 ; INC LR11 1 ;;{% endif %}
 {% elif channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% elif channels != 384 %}
 INC LR5 1 ; INC LR11 1{% if channels != 384 %} ; BLT.S LR5 LR6 output_loop{% endif %} ;;
 {% endif %}
 {% endmacro %}
 {% if channels == 384 %}
 {% for chunk in range(3) %}{{ output_body(chunk) }}{% endfor %}
  {% elif channels == 192 or channels == 144 %}
 {% for chunk in range(2) %}{{ output_body(chunk) }}{% endfor %}
  BLT.S LR2 LR12 row_loop ;;
     {% else %}
 output_loop:
 {{ output_body() }}
 row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 {% endif %}
 // Transpose channel chunks into the consumer's channel-major packed rows.
 {% set width = [128, 64 * out0_d0] | min %}
 {% set group_rows = (64 * out0_d0 + 127) // 128 %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
 {{ imm('LR8',width) }}
 {{ imm('LR9',channels) }}
 {{ imm('LR11',rows) }}
 {{ imm('LR14',((out0_d1 + 63) // 64) * group_rows) }}
pack_channel:
 SET LR4 LR5 ; SET LR10 CR0 ; SET LR15 LR7 ;;
 INC LR15 128 ;;
pack_row:
 SUB LR13 LR11 LR10 ;;
 BLT.S CR0 LR13 pack_count ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single_empty }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B pack_advance ;;
pack_count:
 BLT.S LR13 LR8 pack_setup ;;
 SET LR13 LR8 ;;
pack_setup:
 SUB LR6 LR0 CR1 ; ADD LR1 LR4 LR12 ; LD.MULT R0 LR4 {{ cr.work }} ;;
 ADD LR10 LR10 LR13 ; DEC LR13 2 ;;
 BLT.S LR13 CR0 pack_last ;;
pack_load:
 MULT.EE LR7 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR6 {{ cr.single_empty }}.L ; LD.MULT R1 LR1 {{ cr.work }} ; INC LR6 1 ;;
 MULT.EE LR15 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR6 {{ cr.single_empty }}.L ; INC LR4 {{ k }} ; INC LR1 {{ k }} ; LD.MULT R0 LR4 {{ cr.work }} ; BLT.S LR6 LR13 pack_load ;;
pack_last:
 MULT.EE LR7 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR6 {{ cr.single_empty }}.L ; LD.MULT R1 LR1 {{ cr.work }} ; INC LR6 1 ;;
 MULT.EE LR15 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR6 {{ cr.single_empty }}.L ; INC LR4 {{ k }} ;;
 {% if rows % width %}
 INC LR6 1 ;;
 BLT.S LR6 LR8 pack_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 {% if rows % width %}
 B pack_advance ;;
pack_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 {% endif %}
pack_advance:
 INC LR2 1 ; INC LR3 1 ;;
 BLT.S LR3 LR14 pack_row ;;
 SET LR3 CR0 ; INC.MODP2 LR7 CR1 7 ; DEC LR9 1 ;;
 BNE LR7 CR0 pack_next ;;
 INC LR5 1 ;;
pack_next:
 BNE LR9 CR0 pack_channel ;;
 HALT ;;
