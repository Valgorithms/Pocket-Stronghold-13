/**
 * Obsolete HTML elements some interfaces still use. React 19 types no longer
 * declare them or a global JSX namespace, so they are added to React's.
 */
export {};

declare module 'react' {
  namespace JSX {
    interface IntrinsicElements {
      marquee: any;
      blink: any;
    }
  }
}
