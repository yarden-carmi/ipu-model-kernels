{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // (2 ** bit)) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% set H = in0_d2 %}
{% set W = in0_d3 %}
{% set P = [H, 128 // W] | min %}
{% if W == 14 %}
{{number('LR0', 0x03020100)}}
{{number('LR1', 0x07060504)}}
 SET LR4 LR0 ; SET LR5 LR1 ;;
 ADDBI LRD4 6 ;;
 SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
 DEC LR8 1 ; DEC LR9 1 ; SET LR11 CR0 ;;
plane_fast:
{% macro fastgroup(count) %}
 SET LR2 LR0 ; SET LR3 LR1 ; LD.MULT R0 LR8 {{cr.in0}} ; INC LR8 1 ;;
 SET LR6 LR4 ; SET LR7 LR5 ;;
 {% for j in range(count) %}
 MULT.VE LR11 CR1 0 LR11 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD0 LRD2 0 {% if not loop.first %}; ADDBI LRD6 14 {% endif %};;
 MULT.VE LR11 CR1 0 LR11 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 2 {% if not loop.last %}; LD.MULT R0 LR8 {{cr.in0}} ; INC LR8 1 ; ADDBI LRD2 14 {% endif %};;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{cr.packed_full if count == P else cr.packed_last}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ; INC LR9 1 ;;
{% endmacro %}
 SET LR12 CR0 ;;
groups_fast:
 {{fastgroup(P)}}
 INC LR12 1 ; BLT.S LR12 {{cr.groups}} groups_fast ;;
{% if H % P %}{{fastgroup(H % P)}}{% endif %}
 INC LR10 1 ; BLT.S LR10 {{cr.channels}} plane_fast ;;
 HALT ;;
{% else %}
{{number('LR4', 0x03020100)}}
{{number('LR5', 0x07060504)}}
 SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
 DEC LR9 1 ; DEC LR8 1 ; SET LR11 CR0 ;;
plane:
{% macro group(count) %}
 SET LR6 LR4 ; SET LR7 LR5 ;;
 {% for j in range(count) %}
 SET LR0 LR4 ; SET LR1 LR5 ; SET LR2 LR6 ;;
 SET LR3 LR7 ; LD.MULT R0 LR8 {{cr.in0}} ; INC LR8 1 ;;
 {% for k in range((W + 7) // 8) %}
 {% if k %}ADDBI LRD0 8 ; ADDBI LRD2 8 ;;{% endif %}
 {% if k == (W // 8) and W % 8 %}
 ADDBI LRD0 {{256 - (8 - W % 8)}} ; ADDBI LRD2 {{256 - (8 - W % 8)}} ;;
 MULT.VE LR11 CR1 0 LR11 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD0 LRD2 {{8 - W % 8}} ;;
 {% else %}
 MULT.VE LR11 CR1 0 LR11 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
 {% endif %}
 {% endfor %}
 {% if not loop.last %}ADDBI LRD6 {{W}} ;;{% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{cr.packed_full if count == P else cr.packed_last}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ; INC LR9 1 ;;
{% endmacro %}
{% if H // P %}
 SET LR12 CR0 ;;
groups:
 {{group(P)}}
 INC LR12 1 ; BLT.S LR12 {{cr.groups}} groups ;;
{% endif %}
{% if H % P %}{{group(H % P)}}{% endif %}
 INC LR10 1 ; BLT.S LR10 {{cr.channels}} plane ;;
 HALT ;;
{% endif %}
