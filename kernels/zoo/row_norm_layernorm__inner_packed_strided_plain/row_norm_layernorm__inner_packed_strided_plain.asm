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
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
{% macro reset_chunks() %}
 SET LR5 LR2 ; SET LR9 LR15 ;;
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR5 ;;
 LD.MULT R0 LR5 {{ cr.stage }} ; SET LR1 LR5 ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.SUB ; ADD LR1 LR1 LR12 ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR1 ;;
{% endmacro %}
{% macro addimm(reg,n) %}
 {% for i in range(n // 255) %}INC {{ reg }} 255 ;;{% endfor %}
 {% if n % 255 %}INC {{ reg }} {{ n % 255 }} ;;{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 {# Gather the patches view into channel-major vectors, one row per patch. #}
 SET LR14 LR12 ; SET LR8 CR0 ;;
 {% for batch in range(out0_d0) %}
 SET LR7 CR0 ; SET LR13 CR0 ;;
 gather_block_{{ batch }}:
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
 {% if batch %}ADDBI LRD0 {{ batch }} ;;{% endif %}
 gather_pixel_{{ batch }}:
 SET LR5 LR13 ; SET LR4 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ;;
 {% for chunk in range((channels + 127) // 128) %}
 SET LR6 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ;;
 INC LR10 {{ [128, channels - chunk * 128] | min - 1 }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 {% if [128, channels - chunk * 128] | min > 1 %}
 gather_channel_{{ batch }}_{{ chunk }}:
 MULT.VE LR4 CR1 0 LR4 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR5 {{ (in0_d0 * in0_d2 * in0_d3 + 127) // 128 }} ; INC LR6 1 ;;
 ADDBI LRD2 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR6 LR10 gather_channel_{{ batch }}_{{ chunk }} ;;
 {% endif %}
 MULT.VE LR4 CR1 0 LR4 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR5 {{ (in0_d0 * in0_d2 * in0_d3 + 127) // 128 }} ;;
 ACTIVATE.QUANTIZE identity {{ tail if chunk == ((channels + 127) // 128 - 1) and channels % 128 else full }} {{ iq }} {{ cr.stage }} LR8 ;; INC LR8 1 ;;
 {% endfor %}
 ADDBI LRD0 {{ out0_d0 }} ; INC LR7 1 ; INC LR12 1 ;;
 SET LR10 CR0 ;;
 {% for k in range(out0_d1 // 255) %}INC LR10 255 ;;{% endfor %}
 {% if out0_d1 % 255 %}INC LR10 {{ out0_d1 % 255 }} ;;{% endif %}
 BGE.S LR7 LR10 gather_done_{{ batch }} ;;
 SET LR10 CR0 ;; INC LR10 {{ 128 // out0_d0 }} ;;
 BLT.S LR12 LR10 gather_pixel_{{ batch }} ;;
 INC LR13 1 ; B gather_block_{{ batch }} ;;
 gather_done_{{ batch }}:
 {% endfor %}
 SET LR12 LR14 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 CR0 ;; INC LR13 {{ (channels + 127) // 128 }} ;;
 DEC LR13 1 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.stage }} ;;
 {% if channels % 128 %}
 BEQ LR5 LR6 sum_first_tail ;;
 {% endif %}
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }}{% if channels > 128 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.stage }}{% endif %} ;;
 {# Reserve the last chunk for the final reduction, even when it is full. #}
 {% if channels > 256 %}
sum_loop:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.stage }} ;;
 BLT.S LR5 LR6 sum_loop ;;
 {% endif %}
 {% if channels > 128 %}
 {% set last_ds = tail if channels % 128 else full %}
 MULT.VE LR0 CR1 0 LR0 {{ last_ds }} {{ iq }} ; AGG.SUM LR0 {{ last_ds }}{% if channels % 128 %} ; B sum_done{% endif %} ;;
 {% endif %}
 {% if channels % 128 %}
 sum_first_tail:
 MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
 {% endif %}
sum_done:
 {{ average() }}{{ save(27,3) }}
 {{ reset_chunks() }}
 {{ load_parts(27) }}
 {% if channels % 128 == 0 %}
 SET LR7 LR15 ;;
 DEC LR7 1 ;;
 {% endif %}
center_loop:
 LD.MULT R0 LR5 {{ cr.stage }}{% if channels % 128 == 0 %} ; INC LR7 2{% endif %} ;;
 {{ scalar(first=true,fmt=iq) }} ;;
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
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ; INC LR9 2 ; INC LR5 1 ; BLT.S LR5 LR6 center_loop ;;
 {% endif %}
variance_start:
 SET LR5 LR2 ; SET LR9 LR15 ; {{ scalar(first=true,imm='CR0') }} ;;
 variance_loop:
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {% for slot in ['LR3','LR0','LR3'] %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT R0 LR9 {{ cr.tmp }}{% elif loop.last %} ; INC LR9 1 ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop{% endif %} ;;
 {% endfor %}
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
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
 {{ reset_chunks() }}
 SET LR11 CR0 ;;
 {{ load_parts(0,2) }}
output_loop:
 SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;
 {% for i in range(3) %}
 {{ mac('LR0',loop.first) }}{% if loop.last %} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% if i < 2 %}{{ mac('LR3') }} ; LD.MULT R0 LR10 {{ cr.gamma }} ; INC LR10 {{ (channels + 127) // 128 }} ;;{% endif %}
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R1 LR14 {{ cr.tmp }} ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ;;
 {% for i in range(2) %}
 {% for reg in ['R1','R0'] %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {% for i in range(3) %}
 {{ scalar() }}{% if not loop.last %} ; INC LR10 {{ (channels + 127) // 128 }} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% if channels % 128 %}
 BNE LR5 LR6 output_full ;;
 {{ store(tail) }}
 B row_next ;;
 output_full:
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; B output_loop ;;
 {% else %}
 {{ store(full) }}
 INC LR5 1 ; INC LR11 1 ; BLT.S LR5 LR6 output_loop ;;
 {% endif %}
row_next:
 ADD LR2 LR6 CR1 ;;
 BLT.S LR2 LR12 row_loop ;;
 {# Repack staged patch rows into channel rows with interleaved batch lanes. #}
 SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;; SET LR14 CR0 ;;
 transpose_channel:
 SET LR11 CR0 ; SET LR7 CR0 ;;
 transpose_block:
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 ADDB LRD2 LR10 ;;
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 {% for piece in range(2) %}
 {% for batch in range(out0_d0) %}
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;; SET LR13 LR11 ;;
 {% if batch %}ADDBI LRD4 {{ batch }} ;;{% endif %}
 ADD LR13 LR13 LR9 ;;
 {% if piece %}ADD LR13 LR13 LR12 ;;{% endif %}
 {{ addimm('LR13',batch * out0_d1 * ((channels + 127) // 128)) }}
 SET LR15 CR0 ;;
 {% if out0_d1 % (128 // out0_d0) %}
 {{ addimm('LR15', (out0_d1 // (128 // out0_d0))) }}
 BEQ LR7 LR15 transpose_tail_{{ piece }}_{{ batch }} ;;
 SET LR15 CR0 ;; INC LR15 {{ 128 // out0_d0 }} ; B transpose_count_{{ piece }}_{{ batch }} ;;
 transpose_tail_{{ piece }}_{{ batch }}:
 SET LR15 CR0 ;; INC LR15 {{ out0_d1 % (128 // out0_d0) }} ;;
 transpose_count_{{ piece }}_{{ batch }}:
 {% else %}
 INC LR15 {{ 128 // out0_d0 }} ;;
 {% endif %}
 LD.MULT R0 LR13 {{ cr.stage }} ;;
 DEC LR15 1 ; BEQ LR15 CR0 transpose_last_{{ piece }}_{{ batch }} ;;
 transpose_gather_{{ piece }}_{{ batch }}:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; INC LR13 {{ (channels + 127) // 128 }} ; INC LR6 1 ; LD.MULT R0 LR13 {{ cr.stage }} ;;
 ADDBI LRD4 {{ out0_d0 }} ; BLT.S LR6 LR15 transpose_gather_{{ piece }}_{{ batch }} ;;
 transpose_last_{{ piece }}_{{ batch }}:
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ;;
 {% endfor %}
 {% if not piece %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
 {% else %}
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 {% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;; INC LR8 1 ; INC LR7 1 ;;
 {{ addimm('LR11',(128 // out0_d0) * ((channels + 127) // 128)) }}
 SET LR15 CR0 ;;
 {{ addimm('LR15',(out0_d1 + (128 // out0_d0) - 1) // (128 // out0_d0)) }}
 BLT.S LR7 LR15 transpose_block ;;
 INC LR10 1 ; INC LR14 1 ; SET LR15 CR0 ;; INC LR15 128 ;;
 BLT.S LR10 LR15 transpose_nowrap ;;
 SET LR10 CR0 ; INC LR9 1 ;;
 transpose_nowrap:
 SET LR15 CR0 ;;
 {{ addimm('LR15',channels) }}
 BLT.S LR14 LR15 transpose_channel ;;
 HALT ;;
